function persist_fieldtrip_validation(cfg, record)
%PERSIST_FIELDTRIP_VALIDATION Store a probe result in session and optional cache.
base = eegsl.default_config();
if ~isfield(cfg,'cache'), cfg.cache = base.cache;
else
    fields = fieldnames(base.cache);
    for k = 1:numel(fields)
        if ~isfield(cfg.cache,fields{k}), cfg.cache.(fields{k}) = base.cache.(fields{k}); end
    end
end
if ~isfield(cfg,'paradigm') || isempty(cfg.paradigm), cfg.paradigm = 'resting'; end
eegsl.forward.fieldtrip_validation_status('store',record);
if cfg.cache.enabled && ~isempty(cfg.cache.root)
    cfg.cache.overwrite = true;
    eegsl.common.save_artifact(cfg,'fieldtrip_validation',record.install.key, ...
        record,struct(),'fieldtrip_validation');
end
end
