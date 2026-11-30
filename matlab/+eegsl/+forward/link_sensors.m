function [linked, elecProjected, info] = link_sensors(headmodel, elec, cfg)
%LINK_SENSORS Build/retrieve the FEM sensor transfer stage.
%   For SimBio/DUNEuro, FieldTrip performs the transfer-matrix construction.
%   The expensive operation is timed and recorded. No per-source FEM solves
%   are performed here.
if nargin < 3, cfg = struct(); end
reject_legacy_fieldtrip(cfg);
eegsl.common.reject_legacy_forward_config(cfg);
if isempty(headmodel) || isempty(elec)
    error('eegsl:Forward:MissingInput','headmodel and elec are required.');
end
base = eegsl.default_config();
if isfield(cfg,'forward'), fcfg = merge_struct(base.forward,cfg.forward); else, fcfg = base.forward; end
engine = lower(char(fcfg.engine));
eegsl.common.assert_coordinates(headmodel,elec,'require_unit',true);

if isfield(elec,'unit') && ~isempty(elec.unit) && isfield(headmodel,'unit') && ~isempty(headmodel.unit)
    if ~strcmpi(char(elec.unit),char(headmodel.unit))
        error('eegsl:Forward:UnitMismatch','Electrode and head-model units differ.');
    end
end

t0 = tic;
geometryId = '';
fieldtripVersion = '';
transferFieldChecked = false;
transferField = '';
switch engine
    case {'simbio','duneuro'}
        require_fieldtrip(fcfg,engine);
        if exist('ft_prepare_vol_sens','file') ~= 2
            error('eegsl:Forward:MissingFieldTrip','ft_prepare_vol_sens is required.');
        end
        if (isfield(headmodel,'transfer') && ~isempty(headmodel.transfer)) || ...
                (isfield(headmodel,'eeg_transfer') && ~isempty(headmodel.eeg_transfer)) || ...
                isfield(headmodel,'eegsl_transfer_electrode_id')
            error('eegsl:Forward:AlreadyLinked', ...
                'link_sensors requires an unlinked head model; reuse the previously linked model with its projected electrodes.');
        end
        [linked,elecProjected] = eegsl.forward.call_vol_sens(headmodel,elec,fcfg.fieldtrip.vol_sens);
        if strcmp(engine,'simbio'), transferField = 'transfer';
        else, transferField = 'eeg_transfer'; end
        transferFieldChecked = true;
        if ~isfield(linked,transferField) || isempty(linked.(transferField))
            error('eegsl:Forward:MissingTransfer','%s returned no %s matrix.',engine,transferField);
        end
        geometryId = eegsl.common.content_hash(elecProjected);
        linked.eegsl_transfer_electrode_id = geometryId;
        if exist('ft_version','file') == 2
            try
                fieldtripVersion = ft_version;
            catch err
                warning('eegsl:Forward:FieldTripVersion', ...
                    'Could not determine FieldTrip version: %s',err.message);
            end
        end
    case 'analytic'
        linked = struct('headmodel',headmodel,'elec',elec,'type','analytic-adapter');
        elecProjected = elec;
    otherwise
        error('eegsl:Forward:Engine','Unsupported engine: %s.',engine);
end
elapsed = toc(t0);
info = eegsl.common.provenance('sensor_link',struct( ...
    'engine',engine,'elapsed_seconds',elapsed, ...
    'cache_keys',cache_keys(fcfg), ...
    'electrode_id',eegsl.common.content_hash(elec), ...
    'projected_electrode_id',geometryId,'fieldtrip_version',fieldtripVersion, ...
    'transfer_field_checked',transferFieldChecked,'transfer_field',transferField));
end

function require_fieldtrip(fcfg,engine)
if isfield(fcfg,'require_fieldtrip') && ~fcfg.require_fieldtrip, return; end
if exist('ft_prepare_vol_sens','file') ~= 2
    error('eegsl:Forward:MissingFieldTrip', ...
        'FieldTrip is required for the %s sensor-linking path.',engine);
end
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
