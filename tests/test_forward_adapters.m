function tests = test_forward_adapters()
%TEST_FORWARD_ADAPTERS Dependency-free tests for adapter seams and cache keys.
mesh = struct('pnt',zeros(4,3),'tet',ones(1,4),'unit','mm');
cond = [0.33 0.013 0.33];
elec = struct('chanpos',zeros(8,3),'unit','mm');
sourcemodel = struct('pos',zeros(10,3),'orientation','free','unit','mm');
cfg = struct('forward',struct('engine','analytic','require_fieldtrip',false));
[hm,hmInfo] = eegsl.forward.build_headmodel(mesh,cond,cfg);
[linked,projected,linkInfo] = eegsl.forward.link_sensors(hm,elec,cfg); %#ok<ASGLU>
cfg.forward.analytic.leadfield = struct('leadfield',{randn(8,30)});
[lf,lfInfo] = eegsl.forward.build_leadfield(linked,projected,sourcemodel,cfg); %#ok<ASGLU>
keys = eegsl.forward.forward_cache_keys(mesh,cond,elec,sourcemodel,cfg);
cfg2 = cfg; cfg2.inverse = struct('lambda',0.2);
keysStable = eegsl.forward.forward_cache_keys(mesh,cond,elec,sourcemodel,cfg2);
src2 = sourcemodel; src2.pos(1,1) = src2.pos(1,1)+1;
keysSource = eegsl.forward.forward_cache_keys(mesh,cond,elec,src2,cfg);
elec2 = elec; elec2.chanpos(1,1) = elec2.chanpos(1,1)+1;
keysElec = eegsl.forward.forward_cache_keys(mesh,cond,elec2,sourcemodel,cfg);
tests.adapter = isstruct(hm) && isstruct(linked) && isstruct(lf);
tests.timing = isfield(hmInfo,'elapsed_seconds') && isfield(linkInfo,'elapsed_seconds');
tests.keys = isfield(keys,'stiffness_key') && isfield(keys,'transfer_key') && isfield(keys,'leadfield_key');
tests.keys_stable = isequal(keys,keysStable);
tests.keys_scoped = strcmp(keys.stiffness_key,keysSource.stiffness_key) && ...
    strcmp(keys.transfer_key,keysSource.transfer_key) && ...
    ~strcmp(keys.leadfield_key,keysSource.leadfield_key) && ...
    strcmp(keys.stiffness_key,keysElec.stiffness_key) && ...
    ~strcmp(keys.transfer_key,keysElec.transfer_key) && ...
    ~strcmp(keys.leadfield_key,keysElec.leadfield_key);
tests.orientation = strcmp(lf.orientation,'free');

normals = [1 0 0;0 1 0];
H = randn(8,6);
surfaceSource = struct('pos',randn(2,3),'inside',true(2,1), ...
    'nrm',normals,'orientation','surface-normal');
normalCfg = eegsl.default_config();
normalCfg.forward.engine = 'analytic';
normalCfg.forward.require_fieldtrip = false;
normalCfg.forward.analytic.builder = @(a,b,c,d)struct('leadfield',H); %#ok<NASGU>
normalLf = eegsl.forward.build_leadfield(linked,projected,surfaceSource,normalCfg);
expected = [H(:,1:3)*normals(1,:)',H(:,4:6)*normals(2,:)'];
tests.surface_normal_projection = norm(normalLf.leadfield-expected,'fro') < 1e-12 && ...
    strcmp(normalLf.orientation,'surface-normal') && normalLf.normals_applied;
missingNormals = rmfield(surfaceSource,'nrm');
caught = false;
try
    eegsl.forward.build_leadfield(linked,projected,missingNormals,normalCfg);
catch err
    caught = strcmp(err.identifier,'eegsl:Forward:MissingNormals');
end
tests.missing_normals = caught;

tissueMesh = struct('tissuelabel',{{'scalp','skull'}});
[ordered,condInfo] = eegsl.forward.resolve_conductivity(tissueMesh, ...
    struct('skull',0.01,'scalp',0.43));
tests.conductivity_ordered = isequal(ordered,[0.43;0.01]) && ...
    isequal(condInfo.tissuelabel,{'scalp';'skull'});
tests.conductivity_order_assumed = capture_warning('eegsl:Forward:ConductivityOrderAssumed', ...
    @()eegsl.forward.resolve_conductivity(tissueMesh,[0.43 0.01]));
tests.conductivity_missing = error_id(@()eegsl.forward.resolve_conductivity( ...
    tissueMesh,struct('scalp',0.43)),'eegsl:Forward:ConductivityMissingTissue');
tests.conductivity_extra = error_id(@()eegsl.forward.resolve_conductivity( ...
    tissueMesh,struct('scalp',0.43,'skull',0.01,'brain',0.33)), ...
    'eegsl:Forward:ConductivityExtraTissue');
tests.missing_tissue_labels = error_id(@()eegsl.forward.resolve_conductivity( ...
    struct(),[0.43 0.01]),'eegsl:Forward:MissingTissueLabel');
femCfg = eegsl.default_config();
femMesh = struct('tissuelabel',{{'scalp','skull'}});
keyA = eegsl.forward.forward_cache_keys(femMesh, ...
    struct('scalp',0.43,'skull',0.01),elec,sourcemodel,femCfg);
keyB = eegsl.forward.forward_cache_keys(femMesh, ...
    struct('skull',0.01,'scalp',0.43),elec,sourcemodel,femCfg);
tests.conductivity_key_canonical = isequal(keyA,keyB);
legacyCfg = struct('fieldtrip',struct());
tests.legacy_fieldtrip_config = error_id(@()eegsl.forward.build_headmodel( ...
    mesh,cond,legacyCfg),'eegsl:Forward:LegacyFieldTripConfig');

kv = eegsl.forward.struct2kv(struct('channel',{{'a','b'}},'order',10));
tests.struct2kv_roundtrip = isequal(kv,{'channel',{'a','b'},'order',10});
tests.reserved_option_rejected = error_id(@()eegsl.forward.call_prepare_leadfield( ...
    struct(),struct(),struct(),struct('grid',struct())),'eegsl:Forward:ReservedLeadfieldOption');
oldGeom = struct('elecpos',[],'chanpos',elec.chanpos,'label',{{}},'unit','mm','coordsys','');
fullCfg = eegsl.default_config(); fullCfg.forward.engine = 'analytic'; fullCfg.forward.require_fieldtrip = false;
expectedTransfer = eegsl.common.cache_key('transfer',keys.stiffness_key, ...
    eegsl.common.stage_fingerprint('transfer',fullCfg),eegsl.common.content_hash(oldGeom));
tests.electrode_geometry_stable = strcmp(keys.transfer_key,expectedTransfer);
elecTra = elec; elecTra.tra = eye(8);
keysTra = eegsl.forward.forward_cache_keys(mesh,cond,elecTra,sourcemodel,cfg);
elecTra.tra(1,1) = 2;
keysTraChanged = eegsl.forward.forward_cache_keys(mesh,cond,elecTra,sourcemodel,cfg);
tests.channel_transform_key = ~strcmp(keysTra.transfer_key,keysTraChanged.transfer_key);
guardCfg = fullCfg; guardCfg.forward.transfer_reuse_policy = 'allow_unvalidated';
guardCfg.forward.transfer_electrode_id = 'some-id';
guardKeys = eegsl.forward.forward_cache_keys(mesh,cond,elec,sourcemodel,guardCfg);
tests.guard_options_not_in_keys = isequal(keys,guardKeys);

stubDir = install_stubs('fieldtrip_stubs', ...
    {'ft_prepare_headmodel','ft_prepare_vol_sens','ft_prepare_leadfield','ft_version','sb_transfer'});
stubCleanup = onCleanup(@()remove_stubs(stubDir)); %#ok<NASGU>
[~,validationState] = eegsl.forward.fieldtrip_validation_status('snapshot');
validationCleanup = onCleanup(@()eegsl.forward.fieldtrip_validation_status( ...
    'restore',validationState)); %#ok<NASGU>
clear('ft_prepare_headmodel','ft_prepare_vol_sens','ft_prepare_leadfield','ft_version','sb_transfer');
rehash;
fp = eegsl.forward.fieldtrip_install_fingerprint();
eegsl.forward.fieldtrip_validation_status('store',struct('install',fp,'passed',true,'probe',[]));
stubElec = struct('elecpos',zeros(2,3),'chanpos',zeros(2,3), ...
    'label',{{'a';'b'}},'unit','mm');
stubMesh = struct('unit','mm','tissuelabel',{{'scalp'}});
partialCfg = struct('forward',struct('engine','simbio', ...
    'fieldtrip',struct('vol_sens',struct('channel',{{'a','b'}}))));
stubHeadmodel = eegsl.forward.build_headmodel(stubMesh,struct('scalp',0.4),partialCfg);
[stubLinked,stubProjected,stubInfo] = eegsl.forward.link_sensors(stubHeadmodel,stubElec,partialCfg);
stubSource = struct('pos',[0 0 0;1 1 1],'unit','mm','orientation','free');
[stubLeadfield,stubLfInfo] = eegsl.forward.build_leadfield(stubLinked,stubProjected,stubSource,partialCfg);
tests.adapter_options_and_defaults = isequal(stubLinked.received_vol_sens_options.channel,{'a','b'}) && ...
    strcmp(stubLeadfield.received_cfg.reducerank,'no') && strcmp(stubLeadfield.received_cfg.fixedori,'no') && ...
    isequal(stubLeadfield.received_cfg.sourcemodel,stubSource) && stubLfInfo.transfer_guard.found;
tests.transfer_metadata = strcmp(stubInfo.projected_electrode_id,stubLinked.eegsl_transfer_electrode_id) && ...
    strcmp(stubInfo.fieldtrip_version,'test-stub') && stubInfo.transfer_field_checked;
duneuroCfg = partialCfg; duneuroCfg.forward.engine = 'duneuro';
duneuroHeadmodel = eegsl.forward.build_headmodel(stubMesh,struct('scalp',0.4),duneuroCfg);
[duneuroLinked,duneuroElec,duneuroInfo] = eegsl.forward.link_sensors(duneuroHeadmodel,stubElec,duneuroCfg);
duneuroLf = eegsl.forward.build_leadfield(duneuroLinked,duneuroElec,stubSource,duneuroCfg);
tests.duneuro_transfer_asserted = duneuroInfo.transfer_field_checked && ...
    strcmp(duneuroInfo.transfer_field,'eeg_transfer') && ~isempty(duneuroLinked.eeg_transfer);
% The DUNEuro stub reuses transfers without checking electrodes.
tests.duneuro_pairing = isfield(duneuroLf,'leadfield') && ...
    error_id(@()eegsl.forward.build_leadfield(duneuroLinked,changed_electrode(duneuroElec), ...
    stubSource,duneuroCfg),'eegsl:Forward:TransferElectrodeMismatch');
missingDuneuro = duneuroHeadmodel; missingDuneuro.omit_transfer = true;
tests.duneuro_missing_transfer = error_id(@()eegsl.forward.link_sensors( ...
    missingDuneuro,stubElec,duneuroCfg),'eegsl:Forward:MissingTransfer');
onlyLfCfg = struct('forward',struct('engine','simbio','fieldtrip', ...
    struct('leadfield',struct('reducerank',2))));
[linkedDefault,elecDefault] = eegsl.forward.link_sensors(stubHeadmodel,stubElec,onlyLfCfg);
lfOptions = eegsl.forward.build_leadfield(linkedDefault,elecDefault,stubSource,onlyLfCfg);
tests.partial_leadfield_options = isempty(fieldnames(linkedDefault.received_vol_sens_options)) && ...
    isequal(lfOptions.received_cfg.reducerank,2);
changedElec = stubProjected; changedElec.chanpos(1,1) = 1;
tests.pairing_mismatch = error_id(@()eegsl.forward.build_leadfield(stubLinked,changedElec,stubSource,partialCfg), ...
    'eegsl:Forward:TransferElectrodeMismatch');
tests.relink_rejected = error_id(@()eegsl.forward.link_sensors(stubLinked,stubElec,partialCfg), ...
    'eegsl:Forward:AlreadyLinked');
tests.pairing_missing = error_id(@()eegsl.forward.build_leadfield( ...
    rmfield(stubLinked,'eegsl_transfer_electrode_id'),stubProjected,stubSource,partialCfg), ...
    'eegsl:Forward:TransferElectrodeMissing');
tests.pairing_expected_id = error_id(@()eegsl.forward.assert_transfer_pairing( ...
    stubLinked,stubProjected,'wrong'),'eegsl:Forward:TransferElectrodeMismatch');
missingTransfer = stubHeadmodel; missingTransfer.omit_transfer = true;
tests.missing_transfer = error_id(@()eegsl.forward.link_sensors(missingTransfer,stubElec,partialCfg), ...
    'eegsl:Forward:MissingTransfer');
surfaceSource = struct('pos',[0 0 0;1 1 1],'unit','mm','orientation','surface-normal', ...
    'nrm',[1 0 0;0 1 0]);
surfaceLf = eegsl.forward.build_leadfield(stubLinked,stubProjected,surfaceSource,partialCfg);
rawBlock = reshape(1:6,2,3);
tests.fem_normal_projection = isequal(surfaceLf.leadfield{1},rawBlock(:,1)) && ...
    isequal(surfaceLf.leadfield{2},rawBlock(:,2));
unsafeDir = install_stubs('fieldtrip_unsafe',{'ft_prepare_vol_sens'});
unsafeCleanup = onCleanup(@()remove_stubs(unsafeDir)); %#ok<NASGU>
clear('ft_prepare_vol_sens');
rehash;
unsafeGuard = eegsl.forward.check_transfer_guard();
tests.unsafe_guard_diagnostic = ~unsafeGuard.found;
tests.unsafe_install_requires_validation = ...
    error_id(@()eegsl.forward.build_leadfield(stubLinked,stubProjected,stubSource,partialCfg), ...
    'eegsl:Forward:TransferNotValidated');
bypassCfg = partialCfg; bypassCfg.forward.transfer_reuse_policy = 'allow_unvalidated';
[bypassWarning,bypassLf] = capture_warning('eegsl:Forward:TransferUnvalidated', ...
    @()eegsl.forward.build_leadfield(stubLinked,stubProjected,stubSource,bypassCfg));
tests.guard_override_warns = bypassWarning && isfield(bypassLf,'leadfield');
fp = eegsl.forward.fieldtrip_install_fingerprint();
eegsl.forward.fieldtrip_validation_status('store',struct('install',fp,'passed',true,'probe',[]));
[~,unsafeInfo] = eegsl.forward.build_leadfield(stubLinked,stubProjected,stubSource,partialCfg);
tests.unsafe_guard_not_gate = ~unsafeInfo.transfer_guard.found && ...
    strcmp(unsafeInfo.transfer_validation.status,'validated');

assert_test_checks(tests,'test_forward_adapters');
tests.all_passed = true;
end

function remove_stubs(stubDir)
rmpath(stubDir);
clear('ft_prepare_headmodel','ft_prepare_vol_sens','ft_prepare_leadfield','ft_version','sb_transfer');
rehash;
rmdir(stubDir,'s');
end

function stubDir = install_stubs(fixture,files)
sourceDir = fullfile(fileparts(mfilename('fullpath')),'fixtures',fixture);
stubDir = tempname;
mkdir(stubDir);
try
    for k = 1:numel(files)
        name = [files{k} '.m'];
        copyfile(fullfile(sourceDir,[name '.txt']),fullfile(stubDir,name));
    end
    addpath(stubDir,'-begin');
catch err
    rmdir(stubDir,'s');
    rethrow(err);
end
end

function elec = changed_electrode(elec)
elec.chanpos(1,1) = elec.chanpos(1,1)+1;
end

function caught = error_id(f,id)
caught = false;
try, f(); catch err, caught = strcmp(err.identifier,id); end
end
