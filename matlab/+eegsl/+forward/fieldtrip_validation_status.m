function [status, record] = fieldtrip_validation_status(cfg, value)
%FIELDTRIP_VALIDATION_STATUS Look up or manage explicit installation records.
persistent records
if isempty(records), records = containers.Map('KeyType','char','ValueType','any'); end
record = [];
if nargin >= 1 && (ischar(cfg) || (isstring(cfg) && isscalar(cfg)))
    switch char(cfg)
        case 'clear'
            records = containers.Map('KeyType','char','ValueType','any');
            status = 'cleared';
        case 'snapshot'
            snapshotKeys = sort(keys(records));
            record = struct();
            record.schema_version = 1;
            record.keys = snapshotKeys;
            record.values = values(records,snapshotKeys);
            status = 'snapshotted';
        case 'restore'
            if nargin < 2 || ~isstruct(value) || ~isscalar(value) || ...
                    ~isfield(value,'schema_version') || ~isequal(value.schema_version,1) || ...
                    ~isfield(value,'keys') || ~iscell(value.keys) || ...
                    ~isfield(value,'values') || ~iscell(value.values) || ...
                    numel(value.keys) ~= numel(value.values)
                error('eegsl:Forward:ValidationSnapshot','Invalid FieldTrip validation snapshot.');
            end
            records = containers.Map('KeyType','char','ValueType','any');
            for k = 1:numel(value.keys)
                if ~ischar(value.keys{k}) || isempty(value.keys{k})
                    error('eegsl:Forward:ValidationSnapshot','Snapshot keys must be nonempty character vectors.');
                end
                records(value.keys{k}) = value.values{k};
            end
            status = 'restored';
        case 'store'
            if nargin < 2 || ~isstruct(value) || ~isfield(value,'install') || ...
                    ~isfield(value.install,'key') || isempty(value.install.key) || ...
                    ~isfield(value,'passed') || ~islogical(value.passed) || ~isscalar(value.passed)
                error('eegsl:Forward:ValidationRecord','Invalid FieldTrip validation record.');
            end
            records(value.install.key) = value;
            status = 'stored';
        otherwise
            error('eegsl:Forward:ValidationAction','Unknown validation status action.');
    end
    return;
end
if nargin < 1 || isempty(cfg), cfg = struct(); end
fp = eegsl.forward.fieldtrip_install_fingerprint();
if ~fp.available, status = 'fieldtrip_unavailable'; return; end
if isKey(records,fp.key)
    record = records(fp.key);
else
    cfg = cache_config(cfg);
    if cfg.cache.enabled && ~isempty(cfg.cache.root) && ...
            eegsl.common.has_artifact(cfg,'fieldtrip_validation',fp.key)
        record = eegsl.common.load_artifact(cfg,'fieldtrip_validation',fp.key);
        if ~isstruct(record) || ~isfield(record,'install') || ...
                ~isfield(record.install,'key') || ~strcmp(record.install.key,fp.key) || ...
                ~isfield(record,'passed') || ~islogical(record.passed) || ~isscalar(record.passed)
            error('eegsl:Forward:ValidationRecord','Invalid cached FieldTrip validation record.');
        end
        records(fp.key) = record;
    end
end
if isempty(record), status = 'missing';
elseif record.passed, status = 'validated';
else, status = 'failed'; end
end

function cfg = cache_config(cfg)
base = eegsl.default_config();
if ~isfield(cfg,'cache'), cfg.cache = base.cache;
else
    fields = fieldnames(base.cache);
    for k = 1:numel(fields)
        if ~isfield(cfg.cache,fields{k}), cfg.cache.(fields{k}) = base.cache.(fields{k}); end
    end
end
if ~isfield(cfg,'paradigm') || isempty(cfg.paradigm), cfg.paradigm = 'resting'; end
end
