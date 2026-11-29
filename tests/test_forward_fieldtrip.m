function tests = test_forward_fieldtrip()
%TEST_FORWARD_FIELDTRIP Exercise option forwarding with a small sphere model.
if ~eegsl.common.has_fieldtrip()
    tests.skipped = true;
    tests.skip_reason = 'FieldTrip is not available.';
    tests.all_passed = true;
    return;
end

guard = eegsl.forward.check_transfer_guard();
if ~guard.found
    error('eegsl:Tests:TransferGuard', ...
        'SimBio transfer reuse was not recognized in %s (FieldTrip available: %d).', ...
        guard.file,guard.fieldtrip_available);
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
tests.guard_detected = guard.found;
assert_test_checks(tests,'test_forward_fieldtrip');
tests.skipped = false;
tests.all_passed = true;
end
