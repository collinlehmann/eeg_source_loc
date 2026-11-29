function [seen, varargout] = capture_warning(id, fcn)
%CAPTURE_WARNING Detect a specific warning without printing it.
% Functions that warn are run a second time when outputs are requested.
state = warning('query',id);
restore = onCleanup(@()warning(state)); %#ok<NASGU>
warning('error',id);
seen = false;
try
    if nargout > 1
        [varargout{1:nargout-1}] = fcn();
    else
        fcn();
    end
catch err
    if ~strcmp(err.identifier,id), rethrow(err); end
    seen = true;
    if nargout > 1
        warning('off',id);
        [varargout{1:nargout-1}] = fcn();
    end
end
end
