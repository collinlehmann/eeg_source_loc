function [leadfield, info] = build_leadfield(linked, elec, sourcemodel, cfg)
%BUILD_LEADFIELD Build a FieldTrip-compatible lead field.
%   FEM engines delegate to FieldTrip. The analytic path is adapter-only unless
%   the caller supplies a prepared lead field or a custom builder callback.
if nargin < 4, cfg = struct(); end
reject_legacy_fieldtrip(cfg);
eegsl.common.reject_legacy_forward_config(cfg);
if isempty(sourcemodel)
    error('eegsl:Forward:MissingSourceModel','sourcemodel is required.');
end
base = eegsl.default_config();
if isfield(cfg,'forward'), fcfg = merge_struct(base.forward,cfg.forward); else, fcfg = base.forward; end
engine = lower(char(fcfg.engine));
orientation = resolve_orientation(sourcemodel,fcfg);

if ~isfield(sourcemodel,'pos')
    error('eegsl:Forward:SourceModel','sourcemodel.pos is required.');
end
if strcmp(orientation,'surface-normal') && ...
        (~isfield(sourcemodel,'nrm') || isempty(sourcemodel.nrm))
    error('eegsl:Forward:MissingNormals','surface-normal orientation requires sourcemodel.nrm.');
end
analyticCfg = base.forward.analytic;
if isfield(cfg,'forward') && isfield(cfg.forward,'analytic')
    analyticCfg = merge_struct(analyticCfg,cfg.forward.analytic);
end
legacyAnalytic = isfield(cfg,'analytic_leadfield') || isfield(cfg,'analytic_builder');
if legacyAnalytic
    warning('eegsl:Forward:LegacyAnalyticConfig', ...
        'Use cfg.forward.analytic.headmodel, leadfield, and builder.');
end
if isempty(analyticCfg.leadfield) && isfield(cfg,'analytic_leadfield') && ~isempty(cfg.analytic_leadfield)
    analyticCfg.leadfield = cfg.analytic_leadfield;
end
if isempty(analyticCfg.builder) && isfield(cfg,'analytic_builder') && isa(cfg.analytic_builder,'function_handle')
    analyticCfg.builder = cfg.analytic_builder;
end

t0 = tic;
guard = struct('found',false,'file','','line',NaN,'fieldtrip_available',false);
validation = struct('status','not_applicable','install_key','','probe',[]);
switch engine
    case {'simbio','duneuro'}
        require_fieldtrip(fcfg);
        if exist('ft_prepare_leadfield','file') ~= 2
            error('eegsl:Forward:MissingFieldTrip','ft_prepare_leadfield is required.');
        end
        if strcmp(engine,'simbio')
            try
                guard = eegsl.forward.check_transfer_guard();
            catch err
                warning('eegsl:Forward:TransferGuardDiagnostic', ...
                    'Could not inspect FieldTrip source: %s',err.message);
            end
            if ~isfield(linked,'transfer') || isempty(linked.transfer)
                error('eegsl:Forward:MissingTransfer', ...
                    'Pass the linked head model returned by link_sensors.');
            end
        elseif ~isfield(linked,'eeg_transfer') || isempty(linked.eeg_transfer)
            error('eegsl:Forward:MissingTransfer', ...
                'Pass the DUNEuro linked head model returned by link_sensors.');
        end
        eegsl.forward.assert_transfer_pairing(linked,elec,fcfg.transfer_electrode_id);
        if strcmp(engine,'simbio')
            [status,record] = eegsl.forward.fieldtrip_validation_status(cfg);
            validation.status = status;
            if ~isempty(record)
                validation.install_key = record.install.key;
                if isfield(record,'probe'), validation.probe = record.probe; end
            else
                fp = eegsl.forward.fieldtrip_install_fingerprint();
                validation.install_key = fp.key;
            end
            switch fcfg.transfer_reuse_policy
                case 'require_validated'
                    if ~strcmp(status,'validated')
                        reason = validation_failure_reason(record);
                        error('eegsl:Forward:TransferNotValidated', ...
                            ['FieldTrip transfer reuse is %s. %s Run ' ...
                             'eegsl.forward.validate_fieldtrip_install(cfg), or set ' ...
                             'forward.transfer_reuse_policy to allow_unvalidated to accept possible recomputation.'], ...
                            status,reason);
                    end
                case 'allow_unvalidated'
                    if ~strcmp(status,'validated')
                        reason = validation_failure_reason(record);
                        warning('eegsl:Forward:TransferUnvalidated', ...
                            'Proceeding without validated FieldTrip transfer reuse (status: %s). %s', ...
                            status,reason);
                    end
                otherwise
                    error('eegsl:Config:Enum','Invalid forward.transfer_reuse_policy.');
            end
        end
        leadfield = eegsl.forward.call_prepare_leadfield(linked,elec,sourcemodel,fcfg.fieldtrip.leadfield);
    case 'analytic'
        if ~isempty(analyticCfg.leadfield)
            leadfield = analyticCfg.leadfield;
        elseif isa(analyticCfg.builder,'function_handle')
            leadfield = analyticCfg.builder(linked,elec,sourcemodel,cfg);
        else
            error('eegsl:Forward:AnalyticAdapter', ...
                'Analytic leadfield requires cfg.forward.analytic.leadfield or builder.');
        end
    otherwise
        error('eegsl:Forward:Engine','Unsupported engine: %s.',engine);
end
if strcmp(orientation,'surface-normal')
    [leadfield,normalApplied] = project_normals(leadfield,sourcemodel, ...
        strcmp(engine,'analytic'),analyticCfg.prenormal);
else
    normalApplied = false;
end
elapsed = toc(t0);
leadfield.orientation = orientation;
if strcmp(orientation,'surface-normal'), leadfield.normals_applied = normalApplied; end
leadfield.source_space_id = get_source_id(sourcemodel);
keys = cache_keys(fcfg);
if isfield(keys,'leadfield_key')
    leadfield.leadfield_id = keys.leadfield_key;
else
    leadfield.leadfield_id = eegsl.common.cache_key('leadfield', ...
        leadfield.source_space_id,orientation, ...
        eegsl.common.content_hash(leadfield.leadfield));
end
info = eegsl.common.provenance('leadfield',struct( ...
    'engine',engine,'elapsed_seconds',elapsed,'orientation',orientation, ...
    'cache_keys',keys, ...
    'source_space_id',leadfield.source_space_id, ...
    'leadfield_id',leadfield.leadfield_id,'transfer_guard',guard, ...
    'transfer_validation',validation));
end

function orientation = resolve_orientation(sourcemodel,fcfg)
if isfield(fcfg,'orientation') && ~strcmpi(char(fcfg.orientation),'auto')
    orientation = lower(char(fcfg.orientation));
elseif isfield(sourcemodel,'orientation')
    orientation = lower(char(sourcemodel.orientation));
elseif isfield(sourcemodel,'tri')
    orientation = 'surface-normal';
else
    orientation = 'free';
end
if ~ismember(orientation,{'free','surface-normal','fixed'})
    error('eegsl:Forward:Orientation','Unsupported orientation: %s.',orientation);
end
if strcmp(orientation,'fixed'), orientation = 'surface-normal'; end
end
function [lf,applied] = project_normals(lf,sourcemodel,isAnalytic,prenormal)
nloc = size(sourcemodel.pos,1);
inside = true(nloc,1);
if isfield(sourcemodel,'inside') && ~isempty(sourcemodel.inside)
    inside = logical(sourcemodel.inside(:));
    if numel(inside) ~= nloc
        error('eegsl:Forward:InsideShape','sourcemodel.inside must match sourcemodel.pos.');
    end
end
nrm = double(sourcemodel.nrm);
if ~isequal(size(nrm),[nloc 3])
    error('eegsl:Forward:MissingNormals','sourcemodel.nrm must be N-by-3.');
end
normalLength = sqrt(sum(nrm.^2,2));
if any(normalLength(inside)<=eps)
    error('eegsl:Forward:MissingNormals','Inside source normals must be nonzero.');
end
nrm(inside,:) = nrm(inside,:)./normalLength(inside);
if isstruct(lf) && isfield(lf,'leadfield'), value = lf.leadfield; else, value = lf; end
if iscell(value)
    if numel(value) ~= nloc
        error('eegsl:Forward:AmbiguousBlocks','Lead-field blocks do not match source locations.');
    end
    blocks = value;
    for i = find(inside(:))'
        H = double(blocks{i});
        if isempty(H), error('eegsl:Forward:AmbiguousBlocks','An inside lead-field block is empty.'); end
        if size(H,2) == 3
            blocks{i} = H*nrm(i,:)';
        elseif size(H,2) == 1 && isAnalytic && prenormal
            blocks{i} = H;
        else
            error('eegsl:Forward:AmbiguousBlocks', ...
                'Expected three free-orientation columns, or analytic pre-normalized blocks.');
        end
    end
    if isstruct(lf), lf.leadfield = blocks; else, lf = struct('leadfield',{blocks}); end
elseif isnumeric(value) && ismatrix(value)
    if size(value,2) == 3*nloc
        blocks = cell(1,nloc);
        for i = 1:nloc
            cols = 3*i-2:3*i;
            if inside(i), blocks{i} = value(:,cols)*nrm(i,:)'; else, blocks{i} = []; end
        end
        if all(inside), projected = cat(2,blocks{:}); else, projected = blocks; end
    elseif size(value,2) == nloc && isAnalytic && prenormal
        blocks = arrayfun(@(i)value(:,i),1:nloc,'UniformOutput',false);
        blocks(~inside) = {[]};
        if all(inside), projected = value; else, projected = blocks; end
    else
        error('eegsl:Forward:AmbiguousBlocks', ...
            'Expected three free-orientation columns per source location.');
    end
    if isstruct(lf), lf.leadfield = projected; else, lf = struct('leadfield',projected); end
else
    error('eegsl:Forward:AmbiguousBlocks','Unsupported lead-field block representation.');
end
applied = true;
end
function id = get_source_id(s)
if isfield(s,'source_space_id')
    id = s.source_space_id;
else
    inside = [];
    if isfield(s,'inside'), inside = s.inside; end
    id = eegsl.common.content_hash(struct('pos',s.pos,'inside',inside));
end
end
function require_fieldtrip(fcfg)
if isfield(fcfg,'require_fieldtrip') && ~fcfg.require_fieldtrip, return; end
if exist('ft_prepare_leadfield','file') ~= 2
    error('eegsl:Forward:MissingFieldTrip', ...
        'FieldTrip is required for the FEM lead-field path.');
end
end
function reason = validation_failure_reason(record)
details = {};
if isstruct(record) && isscalar(record)
    if isfield(record,'status')
        value = scalar_text(record.status);
        if ~isempty(value), details{end+1} = ['record status ' value]; end %#ok<AGROW>
    end
    if isfield(record,'error') && isstruct(record.error) && isscalar(record.error)
        identifier = '';
        message = '';
        if isfield(record.error,'identifier'), identifier = scalar_text(record.error.identifier); end
        if isfield(record.error,'message'), message = scalar_text(record.error.message); end
        if ~isempty(identifier) && ~isempty(message)
            details{end+1} = [identifier ': ' message]; %#ok<AGROW>
        elseif ~isempty(identifier)
            details{end+1} = identifier; %#ok<AGROW>
        elseif ~isempty(message)
            details{end+1} = message; %#ok<AGROW>
        end
    end
    if isfield(record,'probe') && isstruct(record.probe) && isscalar(record.probe)
        for field = {'reuse','mismatch'}
            name = field{1};
            if isfield(record.probe,name)
                value = scalar_text(record.probe.(name));
                if ~isempty(value), details{end+1} = ['probe ' name ' ' value]; end %#ok<AGROW>
            end
        end
        if isfield(record.probe,'mismatch_error') && ...
                isstruct(record.probe.mismatch_error) && isscalar(record.probe.mismatch_error)
            identifier = '';
            message = '';
            if isfield(record.probe.mismatch_error,'identifier')
                identifier = scalar_text(record.probe.mismatch_error.identifier);
            end
            if isfield(record.probe.mismatch_error,'message')
                message = scalar_text(record.probe.mismatch_error.message);
            end
            if ~isempty(identifier) && ~isempty(message)
                details{end+1} = ['mismatch error ' identifier ': ' message]; %#ok<AGROW>
            elseif ~isempty(identifier)
                details{end+1} = ['mismatch error ' identifier]; %#ok<AGROW>
            elseif ~isempty(message)
                details{end+1} = ['mismatch error ' message]; %#ok<AGROW>
            end
        end
    end
end
if isempty(details)
    reason = 'No validation details were recorded.';
else
    reason = ['Validation details: ' strjoin(details,'; ') '.'];
end
end
function value = scalar_text(value)
if isstring(value) && isscalar(value), value = char(value); end
if ~ischar(value) || size(value,1) > 1, value = ''; end
end
function keys = cache_keys(fcfg)
keys = struct();
if isfield(fcfg,'cache_keys') && isstruct(fcfg.cache_keys) && ~isempty(fcfg.cache_keys)
    keys = fcfg.cache_keys;
end
end
function out = merge_struct(base,override)
out = base;
for f = fieldnames(override)'
    name = f{1};
    if isfield(out,name) && isstruct(out.(name)) && isscalar(out.(name)) && ...
            isstruct(override.(name)) && isscalar(override.(name))
        out.(name) = merge_struct(out.(name),override.(name));
    else
        out.(name) = override.(name);
    end
end
end
function reject_legacy_fieldtrip(cfg)
if isstruct(cfg) && isfield(cfg,'fieldtrip')
    error('eegsl:Forward:LegacyFieldTripConfig', ...
        'Move cfg.fieldtrip options to cfg.forward.fieldtrip.headmodel, .vol_sens, or .leadfield.');
end
end
