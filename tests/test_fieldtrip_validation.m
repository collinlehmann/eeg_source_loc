function tests = test_fieldtrip_validation()
%TEST_FIELDTRIP_VALIDATION Probe classification, installation records, and gate.
root = tempname;
mkdir(root);
cleanup = onCleanup(@()cleanup_test(root)); %#ok<NASGU>
here = fileparts(mfilename('fullpath'));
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
caught = false;
try
    eegsl.forward.build_leadfield(linked,elec,source,cfg);
catch err
    caught = strcmp(err.identifier,'eegsl:Forward:TransferNotValidated') && contains(err.message,'failed');
end
tests.gate_failed_reason = caught;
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
assert_test_checks(tests,'test_fieldtrip_validation');
tests.all_passed = true;
end

function install_mode(source,dir,mode)
copyfile(fullfile(source,[mode '.m.txt']),fullfile(dir,'ft_prepare_vol_sens.m'),'f');
clear('ft_prepare_vol_sens');
rehash;
end

function cleanup_test(root)
eegsl.forward.fieldtrip_validation_status('clear');
stubDir = fullfile(root,'stubs');
changedDir = fullfile(root,'changed');
if contains([path pathsep],[changedDir pathsep]), rmpath(changedDir); end
if contains([path pathsep],[stubDir pathsep]), rmpath(stubDir); end
clear('ft_prepare_vol_sens','ft_prepare_leadfield','sb_transfer','ft_version');
rehash;
if isfolder(root), rmdir(root,'s'); end
end

function caught = error_id(f,id)
caught = false;
try, f(); catch err, caught = strcmp(err.identifier,id); end
end
