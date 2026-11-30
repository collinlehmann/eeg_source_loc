function result = probe_transfer_reuse(linked, elecProjected, sourcemodel)
%PROBE_TRANSFER_REUSE Measure SimBio transfer reuse and mismatched-electrode handling.
result = struct('reuse','inconclusive','mismatch','inconclusive', ...
    'd1',[],'d2',[],'d3',[],'mismatch_error',struct('identifier','','message',''), ...
    'timings',struct('baseline',NaN,'scaled',NaN,'mismatch',NaN),'passed',false);
t = tic;
a1 = matrix(eegsl.forward.call_prepare_leadfield(linked,elecProjected,sourcemodel,struct()),sourcemodel);
result.timings.baseline = toc(t);
scale = norm(a1,'fro');
if ~isfinite(scale) || scale <= eps
    error('eegsl:Forward:ProbeLeadfield','Probe baseline lead field is zero or nonfinite.');
end
scaled = linked;
scaled.transfer = 2*linked.transfer;
t = tic;
a2 = matrix(eegsl.forward.call_prepare_leadfield(scaled,elecProjected,sourcemodel,struct()),sourcemodel);
result.timings.scaled = toc(t);
result.d1 = norm(a2-a1,'fro')/scale;
result.d2 = norm(a2-2*a1,'fro')/scale;
if result.d2 < 1e-6, result.reuse = 'reuses';
elseif result.d1 < 1e-3, result.reuse = 'recomputes'; end
angle = pi/8;
rotation = [cos(angle),-sin(angle),0;sin(angle),cos(angle),0;0,0,1];
moved = elecProjected;
moved.elecpos(1,:) = (rotation*moved.elecpos(1,:)')';
if isfield(moved,'chanpos') && ~isempty(moved.chanpos)
    moved.chanpos(1,:) = (rotation*moved.chanpos(1,:)')';
end
if norm(moved.elecpos(1,:)-elecProjected.elecpos(1,:)) < 1e-6
    error('eegsl:Forward:ProbeElectrode','Probe electrode movement is too small.');
end
t = tic;
try
    lf3 = eegsl.forward.call_prepare_leadfield(scaled,moved,sourcemodel,struct());
catch err
    result.mismatch = 'rejects';
    result.mismatch_error = struct('identifier',err.identifier,'message',err.message);
end
result.timings.mismatch = toc(t);
if ~strcmp(result.mismatch,'rejects')
    a3 = matrix(lf3,sourcemodel);
    if ~isequal(size(a3),size(a1))
        error('eegsl:Forward:ProbeLeadfield','Mismatch probe returned a different lead-field shape.');
    end
    result.d3 = norm(a3-2*a1,'fro')/scale;
    if result.d3 < 1e-6
        result.mismatch = 'silent_stale_reuse';
    elseif norm(a3-a1,'fro')/scale < 1e-3
        result.mismatch = 'recomputes';
    end
end
result.passed = strcmp(result.reuse,'reuses') && ...
    ismember(result.mismatch,{'rejects','recomputes'});
end

function out = matrix(lf,source)
if ~isfield(lf,'leadfield') || ~iscell(lf.leadfield)
    error('eegsl:Forward:ProbeLeadfield','Expected cell-array lead fields.');
end
if isfield(source,'inside'), inside = source.inside; else, inside = true(size(source.pos,1),1); end
blocks = lf.leadfield(inside);
if isempty(blocks) || any(cellfun(@isempty,blocks))
    error('eegsl:Forward:ProbeLeadfield','Probe requires nonempty inside lead fields.');
end
out = cat(2,blocks{:});
if ~isnumeric(out) || any(~isfinite(out(:)))
    error('eegsl:Forward:ProbeLeadfield','Probe lead field must be finite numeric data.');
end
end
