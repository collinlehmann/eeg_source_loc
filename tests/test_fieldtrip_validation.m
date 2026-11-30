function tests = test_fieldtrip_validation()
%TEST_FIELDTRIP_VALIDATION Probe classification, installation records, and gate.
root = tempname;
mkdir(root);
originalPath = path;
originalAppdata = appdata_snapshot();
[~,sessionValidationState] = eegsl.forward.fieldtrip_validation_status('snapshot');
sentinel = struct('install',struct('key','eegsl:test:pre-existing-validation-record'), ...
    'passed',true);
eegsl.forward.fieldtrip_validation_status('store',sentinel);
[~,originalValidationState] = eegsl.forward.fieldtrip_validation_status('snapshot');
setappdata(0,'eegsl_test_fieldtrip_mode','pre-existing');
testAppdata = appdata_snapshot();
cleanup = onCleanup(@()cleanup_test(root,originalPath,sessionValidationState,originalAppdata)); %#ok<NASGU>
here = fileparts(mfilename('fullpath'));
[orchestrationChecks,skipNotes] = orchestration_checks(here,root);
stubDir = fullfile(root,'stubs'); mkdir(stubDir);
common = fullfile(here,'fixtures','fieldtrip_stubs');
probe = fullfile(here,'fixtures','fieldtrip_probe');
copyfile(fullfile(common,'sb_transfer.m.txt'),fullfile(stubDir,'sb_transfer.m'));
copyfile(fullfile(common,'ft_version.m.txt'),fullfile(stubDir,'ft_version.m'));
copyfile(fullfile(probe,'ft_prepare_leadfield.m.txt'),fullfile(stubDir,'ft_prepare_leadfield.m'));
install_mode(probe,stubDir,'reuse');
addpath(stubDir,'-begin');
clear('ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version');
rehash;
eegsl.forward.fieldtrip_validation_status('clear');
elec = struct('elecpos',[60 0 0;0 60 0],'chanpos',[60 0 0;0 60 0], ...
    'label',{{'a';'b'}},'unit','mm');
linked = struct('transfer',eye(2),'elec',elec, ...
    'eegsl_transfer_electrode_id',eegsl.common.content_hash(elec));
source = struct('pos',[0 0 5;1 0 0],'inside',true(2,1),'unit','mm');
result = eegsl.forward.probe_transfer_reuse(linked,elec,source);
tests.probe_classifies_reuse = result.passed && strcmp(result.reuse,'reuses') && ...
    strcmp(result.mismatch,'rejects');
install_mode(probe,stubDir,'recompute');
result = eegsl.forward.probe_transfer_reuse(linked,elec,source);
tests.probe_classifies_recompute = ~result.passed && strcmp(result.reuse,'recomputes');
install_mode(probe,stubDir,'stale');
result = eegsl.forward.probe_transfer_reuse(linked,elec,source);
tests.probe_classifies_stale = ~result.passed && strcmp(result.reuse,'reuses') && ...
    strcmp(result.mismatch,'silent_stale_reuse');
install_mode(probe,stubDir,'inconclusive');
result = eegsl.forward.probe_transfer_reuse(linked,elec,source);
tests.probe_inconclusive_baseline_fails_closed = ~result.passed && ...
    strcmp(result.reuse,'inconclusive');
install_mode(probe,stubDir,'mismatch_inconclusive');
result = eegsl.forward.probe_transfer_reuse(linked,elec,source);
tests.probe_inconclusive_mismatch_fails_closed = ~result.passed && ...
    strcmp(result.reuse,'reuses') && strcmp(result.mismatch,'inconclusive');
install_mode(probe,stubDir,'reuse');
cfg = eegsl.default_config();
cfg.paradigm = 'resting';
cfg.cache.root = fullfile(root,'cache');
tests.gate_requires_record = error_id(@()eegsl.forward.build_leadfield(linked,elec,source,cfg), ...
    'eegsl:Forward:TransferNotValidated');
fp = eegsl.forward.fieldtrip_install_fingerprint();
record = struct('schema_version',1,'install',fp,'passed',true,'probe',struct('reuse','reuses'));
eegsl.forward.persist_fieldtrip_validation(cfg,record);
[~,info] = eegsl.forward.build_leadfield(linked,elec,source,cfg);
tests.gate_accepts_passing_record = strcmp(info.transfer_validation.status,'validated');
eegsl.forward.fieldtrip_validation_status('clear');
[status,loaded] = eegsl.forward.fieldtrip_validation_status(cfg);
tests.record_persists = strcmp(status,'validated') && strcmp(loaded.install.key,fp.key);
failed = record; failed.passed = false;
eegsl.forward.fieldtrip_validation_status('store',failed);
tests.gate_rejects_failed_record = error_id(@()eegsl.forward.build_leadfield(linked,elec,source,cfg), ...
    'eegsl:Forward:TransferNotValidated');
failed.status = 'probe_error';
failed.error = struct('identifier','stub:ProbeFailed','message','probe detail');
failed.probe = struct('reuse','inconclusive','mismatch','silent_stale_reuse', ...
    'mismatch_error',struct('identifier','stub:MismatchFailed','message','mismatch detail'));
eegsl.forward.fieldtrip_validation_status('store',failed);
caught = false;
try
    eegsl.forward.build_leadfield(linked,elec,source,cfg);
catch err
    caught = strcmp(err.identifier,'eegsl:Forward:TransferNotValidated') && ...
        contains(err.message,'probe_error') && contains(err.message,'stub:ProbeFailed') && ...
        contains(err.message,'probe detail') && contains(err.message,'silent_stale_reuse') && ...
        contains(err.message,'stub:MismatchFailed') && contains(err.message,'mismatch detail');
end
tests.gate_failed_reason = caught;
minimalFailed = struct('install',fp,'passed',false);
eegsl.forward.fieldtrip_validation_status('store',minimalFailed);
minimalCaught = false;
try
    eegsl.forward.build_leadfield(linked,elec,source,cfg);
catch err
    minimalCaught = strcmp(err.identifier,'eegsl:Forward:TransferNotValidated') && ...
        contains(err.message,'No validation details were recorded.');
end
tests.gate_handles_missing_optional_details = minimalCaught;
changedDir = fullfile(root,'changed'); mkdir(changedDir);
copyfile(fullfile(stubDir,'ft_prepare_vol_sens.m'),fullfile(changedDir,'ft_prepare_vol_sens.m'));
fid = fopen(fullfile(changedDir,'ft_prepare_vol_sens.m'),'a');
fprintf(fid,'\n%% installation changed\n'); fclose(fid);
addpath(changedDir,'-begin'); clear('ft_prepare_vol_sens'); rehash;
changedFp = eegsl.forward.fieldtrip_install_fingerprint();
[status,~] = eegsl.forward.fieldtrip_validation_status(cfg);
tests.fingerprint_invalidates = ~strcmp(fp.key,changedFp.key) && strcmp(status,'missing');
cfg.forward.transfer_reuse_policy = 'allow_unvalidated';
[warned,~] = capture_warning('eegsl:Forward:TransferUnvalidated', ...
    @()eegsl.forward.build_leadfield(linked,elec,source,cfg));
tests.allow_unvalidated_warns = warned;
cfg.forward.engine = 'duneuro';
duneuro = linked; duneuro.eeg_transfer = eye(2);
[~,info] = eegsl.forward.build_leadfield(duneuro,elec,source,cfg);
tests.duneuro_not_gated = strcmp(info.transfer_validation.status,'not_applicable');

tests = fingerprint_checks(stubDir,common,root,tests);
tests = version_warning_checks(stubDir,common,root,tests);
for field = fieldnames(orchestrationChecks)'
    tests.(field{1}) = orchestrationChecks.(field{1});
end

cleanup_test(root,originalPath,originalValidationState,testAppdata);
[~,restoredValidationState] = eegsl.forward.fieldtrip_validation_status('snapshot');
tests.state_restored = isequal(path,originalPath) && ...
    isequal(appdata_snapshot(),testAppdata) && ...
    isequaln(restoredValidationState,originalValidationState);
assert_test_checks(tests,'test_fieldtrip_validation');
if ~isempty(skipNotes), tests.skip_notes = skipNotes; end
tests.all_passed = true;
end

function install_mode(source,dir,mode)
copyfile(fullfile(source,[mode '.m.txt']),fullfile(dir,'ft_prepare_vol_sens.m'),'f');
clear('ft_prepare_vol_sens');
rehash;
end

function cleanup_test(root,originalPath,validationState,appdataState)
path(originalPath);
clear('ft_hastoolbox','ft_prepare_mesh','ft_prepare_headmodel', ...
    'ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version','sb_calc_vecx');
rehash;
restore_appdata(appdataState);
eegsl.forward.fieldtrip_validation_status('restore',validationState);
if isfolder(root), rmdir(root,'s'); end
end

function state = appdata_snapshot()
state = getappdata(0);
if isempty(state), state = struct(); end
end

function restore_appdata(state)
current = appdata_snapshot();
for field = fieldnames(current)'
    name = field{1};
    if ~isfield(state,name), rmappdata(0,name); end
end
for field = fieldnames(state)'
    name = field{1};
    setappdata(0,name,state.(name));
end
end

function tests = fingerprint_checks(stubDir,common,root,tests)
fingerprintDir = fullfile(root,'fingerprint');
cloneDir = fullfile(root,'fingerprint-clone');
mkdir(fingerprintDir);
copy_m_files(stubDir,fingerprintDir);
copyfile(fullfile(common,'sb_calc_vecx.m.txt'), ...
    fullfile(fingerprintDir,'sb_calc_vecx.m'));
originalPath = path;
addpath(fingerprintDir,'-begin');
clear('ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version','sb_calc_vecx');
rehash;
base = eegsl.forward.fieldtrip_install_fingerprint();
fid = fopen(fullfile(fingerprintDir,'sb_calc_vecx.m'),'a');
if fid < 0, error('eegsl:Tests:FixtureWrite','Cannot update fingerprint fixture.'); end
fprintf(fid,'\n%% helper changed\n');
fclose(fid);
clear('sb_calc_vecx');
rehash;
changed = eegsl.forward.fieldtrip_install_fingerprint();
mkdir(cloneDir);
copy_m_files(fingerprintDir,cloneDir);
addpath(cloneDir,'-begin');
clear('ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version','sb_calc_vecx');
rehash;
cloned = eegsl.forward.fieldtrip_install_fingerprint();
tests.fingerprint_tracks_simbio_helper = ~strcmp(base.key,changed.key);
tests.fingerprint_ignores_path = strcmp(changed.key,cloned.key) && ...
    ~strcmp(changed.files(1).path,cloned.files(1).path);
path(originalPath);
clear('ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version','sb_calc_vecx');
rehash;
end

function copy_m_files(sourceDir,destinationDir)
files = dir(fullfile(sourceDir,'*.m'));
for k = 1:numel(files)
    copyfile(fullfile(sourceDir,files(k).name), ...
        fullfile(destinationDir,files(k).name));
end
end

function tests = version_warning_checks(stubDir,common,root,tests)
versionDir = fullfile(root,'version-error');
mkdir(versionDir);
copyfile(fullfile(stubDir,'ft_prepare_vol_sens.m'), ...
    fullfile(versionDir,'ft_prepare_vol_sens.m'));
copyfile(fullfile(common,'ft_version_error.m.txt'), ...
    fullfile(versionDir,'ft_version.m'));
originalPath = path;
addpath(versionDir,'-begin');
clear('ft_prepare_vol_sens','ft_version');
rehash;
[resetActionWarning,resetActionOutput] = capture_warning('eegsl:Forward:FieldTripVersion', ...
    @()eegsl.forward.fieldtrip_install_fingerprint('reset_warnings'));
tests.version_warning_reset_only = ~resetActionWarning && isempty(resetActionOutput);
[firstWarning,first] = capture_warning('eegsl:Forward:FieldTripVersion', ...
    @()eegsl.forward.fieldtrip_install_fingerprint());
[secondWarning,second] = capture_warning('eegsl:Forward:FieldTripVersion', ...
    @()eegsl.forward.fieldtrip_install_fingerprint());
eegsl.forward.fieldtrip_install_fingerprint('reset_warnings');
[resetWarning,reset] = capture_warning('eegsl:Forward:FieldTripVersion', ...
    @()eegsl.forward.fieldtrip_install_fingerprint());
copyfile(fullfile(common,'ft_version_error_other.m.txt'), ...
    fullfile(versionDir,'ft_version.m'),'f');
clear('ft_version');
rehash;
[distinctWarning,distinct] = capture_warning('eegsl:Forward:FieldTripVersion', ...
    @()eegsl.forward.fieldtrip_install_fingerprint());
tests.version_error_is_recorded = strcmp(first.version_error,'Simulated FieldTrip version failure.') && ...
    strcmp(second.version_error,first.version_error);
tests.version_warning_once_per_message = firstWarning && ~secondWarning && resetWarning;
tests.version_error_excluded_from_key = strcmp(first.key,second.key) && ...
    strcmp(reset.key,first.key);
tests.distinct_version_errors_warn = distinctWarning && ...
    strcmp(distinct.version_error,'Alternate FieldTrip version failure.');
eegsl.forward.fieldtrip_install_fingerprint('reset_warnings');
path(originalPath);
clear('ft_prepare_vol_sens','ft_version');
rehash;
end

function [tests,skipNotes] = orchestration_checks(here,root)
tests = struct();
skipNotes = {};
if isempty(which('ft_prepare_vol_sens'))
    cfg = eegsl.default_config();
    cfg.cache.root = fullfile(root,'unavailable-cache');
    [~,before] = eegsl.forward.fieldtrip_validation_status('snapshot');
    record = eegsl.forward.validate_fieldtrip_install(cfg);
    [~,after] = eegsl.forward.fieldtrip_validation_status('snapshot');
    tests.fieldtrip_unavailable_is_not_persisted = ...
        strcmp(record.status,'fieldtrip_unavailable') && ~record.install.available && ...
        isequaln(before,after);
else
    tests.fieldtrip_unavailable_is_not_persisted = true;
    skipNotes{end+1} = 'FieldTrip-unavailable orchestration was skipped because FieldTrip is on the path.';
end

stubDir = fullfile(root,'validation-stubs');
mkdir(stubDir);
fixtures = fullfile(here,'fixtures','fieldtrip_validation');
for name = {'ft_hastoolbox','ft_prepare_mesh','ft_prepare_headmodel', ...
        'ft_prepare_vol_sens','ft_prepare_leadfield'}
    copyfile(fullfile(fixtures,[name{1} '.m.txt']), ...
        fullfile(stubDir,[name{1} '.m']));
end
common = fullfile(here,'fixtures','fieldtrip_stubs');
copyfile(fullfile(common,'sb_transfer.m.txt'),fullfile(stubDir,'sb_transfer.m'));
copyfile(fullfile(common,'ft_version.m.txt'),fullfile(stubDir,'ft_version.m'));
originalPath = path;
addpath(stubDir,'-begin');
clear('ft_hastoolbox','ft_prepare_mesh','ft_prepare_headmodel', ...
    'ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version');
rehash;
eegsl.forward.fieldtrip_validation_status('clear');
cfg = eegsl.default_config();
cfg.cache.enabled = true;
cfg.cache.root = fullfile(root,'validation-cache');
cfg.progress.enabled = false;

for field = {'eegsl_test_fieldtrip_segmentation_valid', ...
        'eegsl_test_fieldtrip_in_progress_seen', ...
        'eegsl_test_in_progress_gate_closed'}
    if isappdata(0,field{1}), rmappdata(0,field{1}); end
end
setappdata(0,'eegsl_test_fieldtrip_mode','simbio_unavailable');
record = eegsl.forward.validate_fieldtrip_install(cfg);
[status,~] = eegsl.forward.fieldtrip_validation_status(cfg);
tests.simbio_unavailable_stops_before_mesh = ...
    strcmp(record.status,'simbio_unavailable') && strcmp(status,'failed') && ...
    ~isappdata(0,'eegsl_test_fieldtrip_segmentation_valid');

setappdata(0,'eegsl_test_fieldtrip_mode','check_in_progress');
record = eegsl.forward.validate_fieldtrip_install(cfg);
[status,loaded] = eegsl.forward.fieldtrip_validation_status(cfg);
tests.success_persists_passing_record = strcmp(record.status,'probed') && record.passed && ...
    strcmp(status,'validated') && loaded.passed && ...
    getappdata(0,'eegsl_test_fieldtrip_in_progress_seen') && ...
    getappdata(0,'eegsl_test_in_progress_gate_closed') && ...
    getappdata(0,'eegsl_test_fieldtrip_segmentation_valid') && ...
    eegsl.common.has_artifact(cfg,'fieldtrip_validation',record.install.key);

errorCases = {'mesh_error','stub:MeshFailed'; ...
    'headmodel_error','stub:HeadmodelFailed'; ...
    'link_error','stub:LinkFailed'; ...
    'probe_error','stub:LeadfieldFailed'};
for item = 1:size(errorCases,1)
    mode = errorCases{item,1};
    setappdata(0,'eegsl_test_fieldtrip_mode',mode);
    record = eegsl.forward.validate_fieldtrip_install(cfg);
    [storedStatus,stored] = eegsl.forward.fieldtrip_validation_status(cfg);
    fieldName = [mode '_is_persisted'];
    tests.(fieldName) = strcmp(record.status,'probe_error') && ...
        strcmp(record.error.identifier,errorCases{item,2}) && ~record.passed && ...
        strcmp(storedStatus,'failed') && strcmp(stored.error.identifier,errorCases{item,2}) && ...
        eegsl.common.has_artifact(cfg,'fieldtrip_validation',record.install.key);
end

setappdata(0,'eegsl_test_fieldtrip_mode','installation_changed');
mutationFile = which('ft_prepare_vol_sens');
setappdata(0,'eegsl_test_fieldtrip_mutation_file',mutationFile);
oldFingerprint = eegsl.forward.fieldtrip_install_fingerprint();
record = eegsl.forward.validate_fieldtrip_install(cfg);
[status,~] = eegsl.forward.fieldtrip_validation_status(cfg);
[~,storedMap] = eegsl.forward.fieldtrip_validation_status('snapshot');
oldRecordIndex = find(strcmp(storedMap.keys,oldFingerprint.key),1);
tests.installation_change_fails_closed = ...
    strcmp(record.status,'probe_error') && ...
    strcmp(record.error.identifier,'eegsl:Forward:InstallationChanged') && ...
    strcmp(status,'missing') && ~strcmp(oldFingerprint.key, ...
    eegsl.forward.fieldtrip_install_fingerprint().key) && ...
    ~isempty(oldRecordIndex) && ...
    strcmp(storedMap.values{oldRecordIndex}.status,'probe_error') && ...
    eegsl.common.has_artifact(cfg,'fieldtrip_validation',oldFingerprint.key);

path(originalPath);
clear('ft_hastoolbox','ft_prepare_mesh','ft_prepare_headmodel', ...
    'ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version');
rehash;
end

function caught = error_id(f,id)
caught = false;
try, f(); catch err, caught = strcmp(err.identifier,id); end
end
