function tests = test_config_contracts()
%TEST_CONFIG_CONTRACTS Verify root-schema defaults, normalization, and errors.
lastwarn('');
cfg = eegsl.validate_config(struct('paradigm','resting'));
[~,warningId] = lastwarn;
tests.no_cache_root_warning = ~strcmp(warningId,'eegsl:Config:CacheRoot');
tests.cache_root_still_enforced = false;
try
    eegsl.common.artifact_path(cfg,'k','key');
catch err
    tests.cache_root_still_enforced = strcmp(err.identifier,'eegsl:Cache:Root');
end
tests.defaults = strcmp(cfg.schema_version,'1.0') && ...
    strcmp(cfg.source.mode,'wholebrain') && strcmp(cfg.forward.engine,'simbio');
tests.resting_default_route = isempty(cfg.noise.route);
tests.transfer_guard_defaults = strcmp(cfg.forward.transfer_reuse_policy,'require_validated') && ...
    isempty(cfg.forward.transfer_electrode_id);

caught = false;
try
    eegsl.validate_config(struct('paradigm','resting','forward', ...
        struct('transfer_reuse_policy','invalid')));
catch err
    caught = strcmp(err.identifier,'eegsl:Config:Enum');
end
tests.invalid_transfer_guard = caught;
caught = false;
try
    eegsl.validate_config(struct('paradigm','resting','forward', ...
        struct('require_transfer_guard',true)));
catch err
    caught = strcmp(err.identifier,'eegsl:Config:RenamedField');
end
tests.renamed_config_field = caught;

task = eegsl.validate_config(struct('paradigm','task', ...
    'noise',struct('route','baseline','baseline',[-0.2 0])));
tests.task_baseline = strcmp(task.noise.route,'baseline');

caught = false;
try, eegsl.validate_config(struct('paradigm','resting', ...
    'noise',struct('route','baseline','baseline',[-1 0])));
catch err, caught = strcmp(err.identifier,'eegsl:Config:RestingBaseline'); end
tests.resting_baseline_rejected = caught;

caught = false;
try, eegsl.validate_config(struct('paradigm','task', ...
    'source',struct('min_points',10,'max_points',5)));
catch err, caught = strcmp(err.identifier,'eegsl:Config:SourcePointRange'); end
tests.point_range_rejected = caught;

caught = false;
try, eegsl.validate_config(struct('paradigm','task', ...
    'execution',struct('mode','realtime','realtime',false)));
catch err, caught = strcmp(err.identifier,'eegsl:Config:ExecutionMismatch'); end
tests.execution_mismatch_rejected = caught;

assert_test_checks(tests,'test_config_contracts');
tests.all_passed = true;
end
