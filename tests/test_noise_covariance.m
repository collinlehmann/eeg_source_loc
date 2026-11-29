function tests = test_noise_covariance()
%TEST_NOISE_COVARIANCE Synthetic tests for canonical covariance configuration.
rng(7);
X = randn(8,1500);
data = struct('data',X,'label',{arrayfun(@(k)sprintf('E%d',k),1:8,'UniformOutput',false)});
lf = struct('leadfield',{{randn(8,3),randn(8,3),randn(8,3)}});

cfg = eegsl.default_config();
cfg.paradigm = 'resting';
cfg.noise.route = 'uniform_null';
cfg.noise.max_iterations = 30;
[N,info] = eegsl.noise.estimate_noise_cov(cfg,data,lf,struct());
tests.uniform_shape = isequal(size(N),[8 8]);
tests.uniform_psd = min(eig((N+N')/2)) >= -1e-8;
tests.uniform_metadata = strcmp(info.route,'uniform_null') && isfield(info.route_details,'sigma_max');

cfg.noise.route = 'diagonal';
[~,Nd] = capture_warning('eegsl:Noise:DiagonalResting', ...
    @()eegsl.noise.estimate_noise_cov(cfg,data,[],struct()));
tests.diagonal = norm(Nd-diag(diag(Nd)),'fro') < 1e-12;

cfg.paradigm = 'task';
cfg.noise.route = 'baseline';
cfg.noise.baseline = [-0.2 0.2];
data.trial = {X}; data.time = {linspace(-1,1,size(X,2))};
[Nb,~] = eegsl.noise.estimate_noise_cov(cfg,data,[],struct());
tests.baseline_shape = isequal(size(Nb),[8 8]);

% Legacy top-level input remains accepted but emits a deprecation warning.
legacy = rmfield(cfg,'noise');
legacy.paradigm = 'task';
legacy.noise = struct('route','baseline');
legacy.baseline = [-0.2 0.2];
[legacyWarning,Nlegacy,legacyInfo] = capture_warning('eegsl:Config:LegacyBaseline', ...
    @()eegsl.noise.estimate_noise_cov(legacy,data,[],struct()));
tests.legacy_equivalent = legacyWarning && isequal(size(Nlegacy),[8 8]) && legacyInfo.legacy_migration.baseline;

cfg.noise.baseline = [-0.2 0.2];
caught = false;
try
    eegsl.noise.estimate_noise_cov(cfg,struct('data',X),[],[]);
catch err
    caught = strcmp(err.identifier,'eegsl:Noise:BaselineNoTime');
end
tests.baseline_requires_time = caught;

cfg.noise.route = 'diagonal';
cfg.noise.baseline = [];
tests.rank_warning = capture_warning('eegsl:Noise:RankDeficientNoProjector', ...
    @()eegsl.noise.estimate_noise_cov(cfg,struct('data',repmat((1:1500),8,1)),[],[]));

cfg.noise.route = 'diagonal';
tests.task_diagonal_warning = capture_warning('eegsl:Noise:DiagonalTask', ...
    @()eegsl.noise.estimate_noise_cov(cfg,data,[],[]));

cfg.noise.route = 'emptyroom';
cfg.noise.emptyroom = eye(8);
tests.task_emptyroom_warning = capture_warning('eegsl:Noise:EmptyroomTask', ...
    @()eegsl.noise.estimate_noise_cov(cfg,data,[],[]));

cfg.paradigm = 'resting';
cfg.noise.route = 'uniform_null';
cfg.noise.reg.method = 'loading';
cfg.noise.reg.value = 1e-4;
tests.uniform_null_regularization_warning = capture_warning('eegsl:Noise:RegularizationAfterUniformNull', ...
    @()eegsl.noise.estimate_noise_cov(cfg,struct('data',X),lf,[]));

assert_test_checks(tests,'test_noise_covariance');
tests.all_passed = true;
end