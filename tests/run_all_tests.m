% run_all_tests - Run all RSKtools unit tests and display results.
%
% Usage:
%   cd tests
%   run_all_tests

import matlab.unittest.TestSuite
import matlab.unittest.TestRunner
import matlab.unittest.plugins.DiagnosticsValidationPlugin

% Add RSKtools to path
addpath(fullfile(fileparts(mfilename('fullpath')), '..'));

% Discover all test classes in this directory
suite = TestSuite.fromFolder(fileparts(mfilename('fullpath')), 'IncludingSubfolders', false);

% Run
runner = TestRunner.withTextOutput('Verbosity', 3);
results = runner.run(suite);

% Summary
disp(' ');
disp('=== Summary ===');
fprintf('  Total:  %d\n', numel(results));
fprintf('  Passed: %d\n', sum([results.Passed]));
fprintf('  Failed: %d\n', sum([results.Failed]));
fprintf('  Errors: %d\n', sum([results.Incomplete]));

if any([results.Failed])
    disp(' ');
    disp('Failed tests:');
    failed = results([results.Failed]);
    for i = 1:numel(failed)
        fprintf('  - %s\n', failed(i).Name);
    end
end

% Exit with error code if any failed (useful for CI)
if any([results.Failed]) || any([results.Incomplete])
    error('RSKtools:TestFailure', '%d test(s) failed or errored.', ...
        sum([results.Failed]) + sum([results.Incomplete]));
end
