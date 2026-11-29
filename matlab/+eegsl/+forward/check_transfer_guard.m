function guard = check_transfer_guard()
%CHECK_TRANSFER_GUARD Recognize FieldTrip's known SimBio transfer reuse pattern.
guard = struct('found',false,'file','','line',NaN,'fieldtrip_available',false);
file = which('ft_prepare_vol_sens');
if isempty(file), return; end
guard.fieldtrip_available = true;
guard.file = file;
source = fileread(file);
lines = cellstr(splitlines(string(source)));
inBlock = false;
for k = 1:numel(lines)
    line = strtrim(lines{k});
    if strcmp(line,'%{')
        inBlock = true;
        lines{k} = '';
    elseif strcmp(line,'%}')
        inBlock = false;
        lines{k} = '';
    elseif inBlock
        lines{k} = '';
    else
        lines{k} = regexprep(lines{k},'%.*$','');
    end
end
source = strjoin(lines,newline);
[starts,ends] = regexp(source,'(?m)^[ \t]*case[ \t]+''simbio''[ \t]*$');
pattern = ['if\s*\(?\s*isfield\s*\(\s*headmodel\s*,\s*''transfer''\s*\)' ...
    '\s*&&\s*isfield\s*\(\s*headmodel\s*,\s*''elec''\s*\)\s*\)?' ...
    '[\s\S]*?[\r\n][ \t]*else[ \t]*[\r\n]\s*headmodel\.transfer\s*=\s*sb_transfer\s*\(' ...
    '[^;]*;\s*headmodel\.elec\s*=\s*sens\s*;\s*end(?:\s|$)'];
for k = 1:numel(starts)
    remaining = source(ends(k)+1:end);
    next = regexp(remaining,'(?m)^[ \t]*case[ \t]+', 'start','once');
    if ~isempty(next), remaining = remaining(1:next-1); end
    hit = regexp(remaining,pattern,'start','once');
    calls = regexp(remaining,'sb_transfer\s*\(','start');
    if ~isempty(hit) && numel(calls)==1
        position = ends(k)+hit;
        guard.found = true;
        guard.line = 1+sum(source(1:position-1)==newline);
        return;
    end
end
end
