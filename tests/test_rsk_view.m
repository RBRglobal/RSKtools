classdef test_rsk_view < matlab.unittest.TestCase
% test_rsk_view - Smoke tests for RSKtools plotting functions.
%
% Verifies that plot functions run without error. Each test opens
% the relevant RSK file, processes data as needed, and calls a plot
% function. No assertions on plot content -- no error means pass.

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        V300_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'v300');
        V300_MULTI_RSK = 'ful_cont_3.0.0_profiling.rsk';
        MATLAB_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_profiling.rsk');
        GOLDEN_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'EPd_wave_2.0.0_profiling.rsk');
        MOORED_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_moor.rsk');
    end

    methods (TestMethodTeardown)
        function closeAllFigures(~)
            close all;
        end
    end

    methods (Test)

        function test_plotdata(testCase) %#ok<MANU>
        % Smoke test: RSKplotdata on continuous data.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            RSKplotdata(rsk);
        end

        function test_plotdata_channel(testCase) %#ok<MANU>
        % Smoke test: RSKplotdata with a single channel selection.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);
            RSKplotdata(rsk, 'channel', 'Pressure');
        end

        function test_plotprofiles(testCase) %#ok<MANU>
        % Smoke test: RSKplotprofiles with channel and direction options.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderiveseapressure(rsk);
            RSKplotprofiles(rsk, 'channel', {'Conductivity','Temperature'}, 'direction', 'down');
        end

        function test_images(testCase) %#ok<MANU>
        % Smoke test: RSKimages after bin-averaging.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKbinaverage(rsk, 'direction', 'down', 'binSize', 0.5);
            RSKimages(rsk, 'channel', 'Temperature', 'direction', 'down');
        end

        function test_images_multischedule_default_single_schedule(testCase)
        % RSKimages should default to one generic default schedule on multi-schedule files.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKfindprofiles(rsk);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivedepth(rsk, 'schedules', 'all');
            rsk = RSKderivevelocity(rsk, 'schedules', 'all');
            rsk = RSKbinaverage(rsk, 'direction', 'down', 'binSize', 0.5, 'schedule', 'default');

            [handles, axesHandle, rsk] = RSKimages(rsk, 'channel', 'Velocity', 'direction', 'down');

            testCase.verifyEqual(numel(handles), 1, ...
                'Default multi-schedule RSKimages call should create one image.');
            testCase.verifyEqual(numel(axesHandle), 1, ...
                'Default multi-schedule RSKimages call should create one axes.');
            testCase.verifyTrue(isscalar(rsk.im), ...
                'RSK.im should contain one generated image struct.');
            testCase.verifyEqual(rsk.im.scheduleLabel, 's.CTD', ...
                'Default multi-schedule RSKimages call should use the generic default schedule label.');
        end

        function test_images_rejects_schedules_parameter(testCase)
        % RSKimages should use the singular schedule parameter only.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKfindprofiles(rsk);
            rsk = RSKreadprofiles(rsk);

            testCase.verifyError( ...
                @() RSKimages(rsk, 'channel', 'Temperature', 'direction', 'down', ...
                               'schedules', {'s.CTD', 's.ODO'}), ...
                'MATLAB:InputParser:UnmatchedParameter');
        end

        function test_images_rejects_numeric_schedule(testCase)
        % RSKimages should not accept numeric schedule IDs publicly.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKfindprofiles(rsk);
            rsk = RSKreadprofiles(rsk);

            testCase.verifyError( ...
                @() RSKimages(rsk, 'channel', 'Temperature', 'direction', 'down', ...
                               'schedule', 1), ...
                'MATLAB:InputParser:ArgumentFailedValidation');
        end

        function test_plotTS(testCase) %#ok<MANU>
        % Smoke test: RSKplotTS with profile and direction options.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderivesalinity(rsk);
            RSKplotTS(rsk, 'profile', [1 2 3], 'direction', 'down');
        end

        function test_plotdata_moored(testCase) %#ok<MANU>
        % Smoke test: RSKplotdata on moored (non-profiling) data.
            rsk = RSKopen(testCase.MOORED_RSK);
            rsk = RSKreaddata(rsk);
            RSKplotdata(rsk);
        end

        function test_plotdata_flat_schedule_cell(testCase)
        % Flat cell array of schedule labels should apply to one channel as a schedule set.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivedepth(rsk, 'schedules', 'all');
            rsk = RSKderivevelocity(rsk, 'schedules', 'all');
            [~, axesHandle] = RSKplotdata(rsk, 'channel', 'Velocity', ...
                                          'schedules', {'s.CTD', 's.ODO'});

            lines = findobj(axesHandle, 'Type', 'line');
            testCase.verifyEqual(numel(lines), 2, ...
                'Flat schedule label cell should plot one line per selected schedule.');
        end

        function test_plotprofiles_flat_schedule_cell(testCase)
        % Flat cell array of schedule labels should apply to one profile channel as a schedule set.
            rsk = RSKopen(fullfile(testCase.V300_DIR, testCase.V300_MULTI_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKfindprofiles(rsk);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderiveseapressure(rsk, 'schedules', 'all');
            rsk = RSKderivedepth(rsk, 'schedules', 'all');
            rsk = RSKderivevelocity(rsk, 'schedules', 'all');
            [~, axesHandle] = RSKplotprofiles(rsk, 'channel', 'Velocity', ...
                                              'profile', 1, ...
                                              'direction', 'down', ...
                                              'schedules', {'s.CTD', 's.ODO'});

            lines = findobj(axesHandle, 'Type', 'line');
            testCase.verifyEqual(numel(lines), 2, ...
                'Flat schedule label cell should plot one line per selected schedule.');
        end

    end
end
