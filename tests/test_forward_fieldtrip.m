function tests = test_forward_fieldtrip()
%TEST_FORWARD_FIELDTRIP Exercise option forwarding with a small sphere model.
[~,validationState] = eegsl.forward.fieldtrip_validation_status('snapshot');
cleanup = onCleanup(@()eegsl.forward.fieldtrip_validation_status( ...
    'restore',validationState)); %#ok<NASGU>
if ~eegsl.common.has_fieldtrip()
    tests.skipped = true;
    tests.skip_reason = 'FieldTrip is not available.';
    tests.all_passed = true;
    return;
end

theta = (0:7)'*2*pi/8;
pos = 100*[cos(theta),sin(theta),zeros(8,1)];
labels = arrayfun(@(k)sprintf('E%d',k),1:8,'UniformOutput',false)';
elec = struct('elecpos',pos,'chanpos',pos,'label',{labels},'unit','mm');
headmodel = struct('type','singlesphere','o',[0 0 0],'r',100,'cond',0.33,'unit','mm');
[linked,projected] = eegsl.forward.call_vol_sens(headmodel,elec, ...
    struct('channel',{labels(1:4)}));
tests.vol_sens_options_forwarded = isequal(projected.label(:),labels(1:4));
source = struct('pos',[0 0 5;10 0 10;-10 0 10],'inside',true(3,1),'unit','mm');
lf = eegsl.forward.call_prepare_leadfield(linked,projected,source, ...
    struct('channel',{labels(1:3)},'reducerank','no'));
blocks = lf.leadfield(source.inside);
tests.leadfield_options_forwarded = numel(blocks)==3 && ...
    all(cellfun(@(x)isequal(size(x),[3 3]),blocks));
if exist('ft_hastoolbox','file') == 2 && ft_hastoolbox('simbio',0,1)
    root = tempname; mkdir(root);
    cleanup = onCleanup(@()cleanup_validation(root,validationState)); %#ok<NASGU>
    cfg = eegsl.default_config();
    cfg.paradigm = 'resting';
    cfg.cache.root = root;
    record = eegsl.forward.validate_fieldtrip_install(cfg);
    if ~strcmp(record.status,'probed')
        error('eegsl:Tests:TransferProbe','FieldTrip validation failed (%s): %s %s', ...
            record.status,record.error.identifier,record.error.message);
    end
    tests.probe_passes = record.passed && strcmp(record.probe.reuse,'reuses') && ...
        record.probe.d2 < 1e-6 && ismember(record.probe.mismatch,{'rejects','recomputes'});
    [status,~] = eegsl.forward.fieldtrip_validation_status(cfg);
    tests.validation_record = strcmp(status,'validated') && ...
        eegsl.common.has_artifact(cfg,'fieldtrip_validation',record.install.key);
    fprintf('SimBio validation: %d mesh elements, link %.3f s, probe %.3f/%.3f/%.3f s\n', ...
        record.n_mesh_elements,record.link_seconds,record.probe.timings.baseline, ...
        record.probe.timings.scaled,record.probe.timings.mismatch);
    if record.transfer_guard_diagnostic.found ~= strcmp(record.probe.reuse,'reuses')
        fprintf('Note: transfer source diagnostic does not agree with the behavioral probe.\n');
    end
else
    fprintf('SimBio probe skipped: SimBio unavailable.\n');
    skipNotes = {'SimBio-specific probe skipped: SimBio is unavailable.'};
end
assert_test_checks(tests,'test_forward_fieldtrip');
tests.skipped = false;
if exist('skipNotes','var'), tests.skip_notes = skipNotes; end
tests.all_passed = true;
end

function cleanup_validation(root,validationState)
eegsl.forward.fieldtrip_validation_status('restore',validationState);
if isfolder(root), rmdir(root,'s'); end
end
