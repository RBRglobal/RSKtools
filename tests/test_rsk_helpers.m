classdef test_rsk_helpers < matlab.unittest.TestCase
% test_rsk_helpers - Direct coverage for previously-untested public helper
% functions (readsamplingperiod, getdataindex, RSKsettings,
% RSKdefaultsettings, RSKappendtolog, RSKerror). Expected outputs verified by
% running each against the v3.0.0 multi-schedule fixture.

    properties (Constant)
        V300_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'v300');
        V300_MULTI_RSK = 'ful_cont_3.0.0_profiling.rsk';
    end

    methods (Access = private)
        function rsk = openMulti(testCase)
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
        end
    end

    methods (Test)

        function test_readsamplingperiod(testCase)
            rsk = testCase.openMulti();
            sp = readsamplingperiod(rsk);
            testCase.verifyTrue(isnumeric(sp), 'sampling period must be numeric');
            testCase.verifyTrue(all(sp > 0), 'sampling period must be positive');
            % 8 Hz CTD schedule on this fixture -> 0.125 s.
            testCase.verifyEqual(sp(1), 0.125, 'AbsTol', 1e-9);
        end

        function test_getdataindex(testCase)
            rsk = testCase.openMulti();
            rsk = RSKreadprofiles(rsk);
            idx = getdataindex(rsk, 1, 'down', 'scheduleId', 1);
            testCase.verifyNotEmpty(idx);
            testCase.verifyTrue(all(idx >= 1), 'data indices must be 1-based positive');
        end

        function test_RSKsettings_has_expected_fields(testCase)
            s = RSKsettings;
            expected = {'seawaterLibrary', 'atmosphericPressure', ...
                        'pressureThreshold', 'soundSpeedAlgorithm'};
            for k = 1:numel(expected)
                testCase.verifyTrue(isfield(s, expected{k}), ...
                    sprintf('RSKsettings missing field %s', expected{k}));
            end
        end

        function test_RSKdefaultsettings_matches_settings_fields(testCase)
            testCase.verifyEqual(sort(fieldnames(RSKdefaultsettings)), ...
                                 sort(fieldnames(RSKsettings)), ...
                'RSKdefaultsettings and RSKsettings should expose the same fields');
        end

        function test_RSKappendtolog_grows_log(testCase)
            % RSK.log is an Nx2 cell of [timestamp, message]; appending adds one row.
            rsk = testCase.openMulti();
            n0 = size(rsk.log, 1);
            rsk = RSKappendtolog(rsk, 'helper coverage test entry');
            testCase.verifyEqual(size(rsk.log, 1), n0 + 1, ...
                'RSKappendtolog should append exactly one log row');
            testCase.verifyEqual(rsk.log{end, end}, 'helper coverage test entry', ...
                'the appended message should be stored verbatim');
        end

        function test_RSKerror_throws_with_printf_formatting(testCase)
            threw = false;
            try
                RSKerror('boom %d', 5);
            catch ME
                threw = true;
                testCase.verifyEqual(ME.message, 'boom 5', ...
                    'RSKerror should sprintf-format its arguments');
            end
            testCase.verifyTrue(threw, 'RSKerror must throw');
        end

    end
end
