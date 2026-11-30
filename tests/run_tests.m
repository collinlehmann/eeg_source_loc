function results = run_tests()
%RUN_TESTS Run every tests/test*.m suite; error at the end if any failed.
here = fileparts(mfilename('fullpath'));
root = fileparts(here);
addpath(genpath(fullfile(root,'matlab')));
addpath(here);
addpath(fullfile(here,'helpers'));
files = dir(fullfile(here,'test*.m'));
names = erase({files.name},'.m');
results = struct('name',names,'passed',false,'skipped',false, ...
    'skip_reason','','skip_notes',{{}},'message','');
for k = 1:numel(names)
    try
        r = feval(names{k});
        results(k).passed = isstruct(r) && isfield(r,'all_passed') && r.all_passed;
        if ~results(k).passed
            results(k).message = 'Suite returned all_passed=false or no all_passed field.';
        else
            if isfield(r,'skipped')
                if ~islogical(r.skipped) || ~isscalar(r.skipped)
                    error('eegsl:Tests:SkipMetadata','Suite skipped must be a logical scalar.');
                end
                results(k).skipped = r.skipped;
            end
            if isfield(r,'skip_reason')
                results(k).skip_reason = skip_text(r.skip_reason);
            end
            if isfield(r,'skip_notes')
                notes = r.skip_notes;
                if isstring(notes), notes = cellstr(notes(:)); end
                if ischar(notes), notes = {notes}; end
                if ~iscellstr(notes)
                    error('eegsl:Tests:SkipMetadata','Suite skip_notes must be text or a cell array of text.');
                end
                results(k).skip_notes = notes(:)';
            end
            if results(k).skipped && isempty(results(k).skip_reason)
                error('eegsl:Tests:SkipMetadata','A skipped suite must provide skip_reason.');
            end
        end
    catch err
        results(k).passed = false;
        results(k).message = sprintf('%s: %s',err.identifier,err.message);
    end
    if results(k).passed && results(k).skipped
        fprintf('SKIP %s  %s\n',names{k},results(k).skip_reason);
    elseif results(k).passed && ~isempty(results(k).skip_notes)
        fprintf('PASS %s  partial skips: %s\n',names{k},strjoin(results(k).skip_notes,'; '));
    elseif results(k).passed
        fprintf('PASS %s\n',names{k});
    else
        fprintf(2,'FAIL %s  %s\n',names{k},results(k).message);
    end
end
failed = names(~[results.passed]);
hadSkips = false(size(results));
for k = 1:numel(results)
    hadSkips(k) = results(k).skipped || ~isempty(results(k).skip_notes);
end
fprintf('Summary: %d passed (including %d skipped), %d suites with skips, %d failed.\n', ...
    sum([results.passed]),sum([results.passed] & [results.skipped]), ...
    sum([results.passed] & hadSkips),numel(failed));
if ~isempty(failed)
    error('eegsl:Tests:Failed','Failed suites: %s',strjoin(failed,', '));
end
end

function value = skip_text(value)
if isstring(value) && isscalar(value), value = char(value); end
if ~ischar(value) || size(value,1) > 1
    error('eegsl:Tests:SkipMetadata','Suite skip_reason must be scalar text.');
end
end
