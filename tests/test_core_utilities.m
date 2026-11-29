function tests = test_core_utilities()
%TEST_CORE_UTILITIES Dependency-free smoke tests for core utilities.
tests = struct();

cfg = eegsl.validate_config(struct('paradigm','task'));
tests.config_default = strcmp(cfg.paradigm,'task');

same1 = eegsl.common.content_hash(struct('a',1,'b',[2 3]));
same2 = eegsl.common.content_hash(struct('a',1,'b',[2 3]));
tests.hash_deterministic = strcmp(same1,same2);

coord = eegsl.common.assert_coordinates(struct('unit','mm'),struct('unit','mm'));
tests.coordinate_check = strcmp(coord.units,'mm');
missing = false;
try
    eegsl.common.assert_coordinates(struct(), 'require_unit',true);
catch err
    missing = strcmp(err.identifier,'eegsl:Coordinates:MissingUnit');
end
tests.missing_unit = missing;
coordsysMismatch = false;
try
    eegsl.common.assert_coordinates(struct('coordsys','ras'), ...
        struct('coordsys','mni'));
catch err
    coordsysMismatch = strcmp(err.identifier,'eegsl:Coordinates:CoordsysMismatch');
end
tests.coordsys_mismatch = coordsysMismatch;
missingCoordsys = false;
try
    eegsl.common.assert_coordinates(struct('unit','mm'), ...
        'require_coordsys',true);
catch err
    missingCoordsys = strcmp(err.identifier,'eegsl:Coordinates:MissingCoordsys');
end
tests.missing_coordsys = missingCoordsys;

state = warning('query','eegsl:Tests:ExpectedWarning');
[seen,value] = capture_warning('eegsl:Tests:ExpectedWarning',@warning_with_output);
after = warning('query','eegsl:Tests:ExpectedWarning');
tests.warning_capture = seen && value == 42 && strcmp(state.state,after.state);
tests.warning_absent = ~capture_warning('eegsl:Tests:ExpectedWarning',@()42);
caught = false;
try
    capture_warning('eegsl:Tests:ExpectedWarning',@()error('eegsl:Tests:Other','other'));
catch err
    caught = strcmp(err.identifier,'eegsl:Tests:Other');
end
after = warning('query','eegsl:Tests:ExpectedWarning');
tests.warning_error_propagation = caught && strcmp(state.state,after.state);

assert_test_checks(tests,'test_core_utilities');
tests.all_passed = true;
end

function value = warning_with_output()
warning('eegsl:Tests:ExpectedWarning','Expected warning.');
value = 42;
end
