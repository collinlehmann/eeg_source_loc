function geometry = electrode_geometry(elec)
%ELECTRODE_GEOMETRY Canonical electrode geometry for forward cache keys.
geometry = struct('elecpos',getf(elec,'elecpos',[]), ...
    'chanpos',getf(elec,'chanpos',[]),'label',{getf(elec,'label',{})}, ...
    'unit',getf(elec,'unit',''),'coordsys',getf(elec,'coordsys',''));
end

function value = getf(s,name,default)
if isfield(s,name) && ~isempty(s.(name)), value = s.(name); else, value = default; end
end
