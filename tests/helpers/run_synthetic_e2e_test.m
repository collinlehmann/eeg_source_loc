function result = run_synthetic_e2e_test(cfg)
%RUN_SYNTHETIC_E2E_TEST Suppress expected synthetic-fixture warnings per call.
ids = {'eegsl:Noise:DiagonalResting','eegsl:Normalization:ShortWindow', ...
    'eegsl:Normalization:StableState'};
states = repmat(warning('query',ids{1}),1,numel(ids));
for k = 1:numel(ids), states(k) = warning('query',ids{k}); end
restore = onCleanup(@()warning(states)); %#ok<NASGU>
for k = 1:numel(ids), warning('off',ids{k}); end
result = eegsl.validate_synthetic_e2e(cfg);
end
