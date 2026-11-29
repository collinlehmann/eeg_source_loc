function leadfield = call_prepare_leadfield(linked, elec, sourcemodel, opts)
%CALL_PREPARE_LEADFIELD Prepare free-orientation FieldTrip lead fields.
if nargin < 4 || isempty(opts), opts = struct(); end
if ~isstruct(opts) || ~isscalar(opts)
    error('eegsl:Forward:LeadfieldOptions','leadfield options must be a scalar struct.');
end
reserved = {'grid','vol','sourcemodel','headmodel','elec','fixedori'};
if any(isfield(opts,reserved))
    error('eegsl:Forward:ReservedLeadfieldOption', ...
        'Leadfield options cannot override adapter-owned geometry or fixedori.');
end
opts.sourcemodel = sourcemodel;
opts.headmodel = linked;
opts.elec = elec;
if ~isfield(opts,'reducerank'), opts.reducerank = 'no'; end
if ~isfield(opts,'normalize'), opts.normalize = 'no'; end
opts.fixedori = 'no';
leadfield = ft_prepare_leadfield(opts);
end
