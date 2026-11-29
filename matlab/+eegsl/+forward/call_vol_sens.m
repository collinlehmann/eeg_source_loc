function [linked, sens] = call_vol_sens(headmodel, elec, opts)
%CALL_VOL_SENS Pass volume-sensor options as FieldTrip name/value pairs.
if nargin < 3 || isempty(opts), opts = struct(); end
if ~isstruct(opts) || ~isscalar(opts)
    error('eegsl:Forward:VolSensOptions','vol_sens options must be a scalar struct.');
end
kv = eegsl.forward.struct2kv(opts);
[linked,sens] = ft_prepare_vol_sens(headmodel,elec,kv{:});
end
