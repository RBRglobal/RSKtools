classdef test_rsk_other < matlab.unittest.TestCase
% test_rsk_other - Tests for miscellaneous RSKtools functions.
%
% Covers RSKcreate, RSKaddchannel, RSKprintchannels, and RSKremovecasts.

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        MATLAB_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_profiling.rsk');
        GOLDEN_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'EPd_wave_2.0.0_profiling.rsk');
        MOORED_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'ful_cont_2.18.2_moor.rsk');
    end

    methods (Test)

        function test_RSKcreate(testCase)
        % Create an RSK from scratch and verify its structure.
            tstamp = [datenum(2022,5,3,0,0,0); ...
                      datenum(2022,5,3,0,0,2); ...
                      datenum(2022,5,3,0,0,4)];
            values = [39.9973, 16.2695, 10.1034; ...
                      39.9873, 16.2648, 10.1266; ...
                      39.9887, 16.2553, 10.1247];
            channels = {'Conductivity','Temperature','Pressure'};
            units = {'mS/cm','°C','dbar'};

            rsk = RSKcreate('tstamp', tstamp, 'values', values, ...
                            'channel', channels, 'unit', units);

            % Verify channel count
            testCase.verifyEqual(numel(rsk.channels), 3, ...
                'Created RSK should have 3 channels.');

            % Verify channel names
            for k = 1:3
                testCase.verifyEqual(rsk.channels(k).longName, channels{k}, ...
                    sprintf('Channel %d longName should be %s.', k, channels{k}));
            end

            % Verify data values match input
            testCase.verifyEqual(rsk.data.values, values, ...
                'Created RSK data.values should match input values.');

            % Verify timestamps match input
            testCase.verifyEqual(rsk.data.tstamp, tstamp, ...
                'Created RSK data.tstamp should match input timestamps.');
        end

        function test_RSKaddchannel(testCase)
        % Add a new channel to an existing RSK and verify it is present.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);

            nSamples = size(rsk.data.values, 1);
            newdata.values = ones(nSamples, 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, ...
                                'channel', 'test_channel', 'unit', 'test');

            % Verify channel appears in rsk.channels
            channelNames = {rsk.channels.longName};
            testCase.verifyTrue(ismember('test_channel', channelNames), ...
                'test_channel should appear in rsk.channels after RSKaddchannel.');

            % Verify getchannelindex finds it
            idx = getchannelindex(rsk, 'test_channel');
            testCase.verifyGreaterThan(idx, 0, ...
                'getchannelindex should return a positive index for the new channel.');

            % Verify data column matches
            testCase.verifyEqual(rsk.data.values(:, idx), ones(nSamples, 1), ...
                'New channel data column should be all ones.');
        end

        function test_RSKaddchannel_empty_unit(testCase)
        % Adding a channel with an empty-string unit must
        % succeed and store the unit as '' (previously the empty unit was
        % rejected by addchannelmetadata, so the channel was never added
        % and a downstream "no such channel" error fired).
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreaddata(rsk);

            nSamples = size(rsk.data.values, 1);
            newdata.values = ones(nSamples, 1);
            rsk = RSKaddchannel(rsk, 'data', newdata, ...
                                'channel', 'Practical Salinity', 'unit', '');

            % Verify channel appears in rsk.channels
            channelNames = {rsk.channels.longName};
            testCase.verifyTrue(ismember('Practical Salinity', channelNames), ...
                'Practical Salinity channel should be added even with an empty unit.');

            % Verify the empty unit is stored as an empty char
            idx = getchannelindex(rsk, 'Practical Salinity');
            testCase.verifyTrue( ...
                ischar(rsk.channels(idx).units) && isempty(rsk.channels(idx).units), ...
                'Empty unit should be stored as an empty char.');

            % Verify data column matches
            testCase.verifyEqual(rsk.data.values(:, idx), ones(nSamples, 1), ...
                'New channel data column should be all ones.');
        end

        function test_RSKprintchannels(testCase)
        % Verify RSKprintchannels output contains expected channel names.
            rsk = RSKopen(testCase.MATLAB_RSK);
            output = evalc('RSKprintchannels(rsk)');

            testCase.verifyTrue(contains(output, 'Temperature'), ...
                'RSKprintchannels output should contain Temperature.');
            testCase.verifyTrue(contains(output, 'Conductivity'), ...
                'RSKprintchannels output should contain Conductivity.');
        end

        function test_RSKremovecasts(testCase)
        % Remove upcasts and verify they are gone.
            rsk = RSKopen(testCase.MATLAB_RSK);
            rsk = RSKreadprofiles(rsk);

            nBefore = numel(rsk.data);
            rsk = RSKremovecasts(rsk, 'direction', 'up');
            nAfter = numel(rsk.data);

            testCase.verifyLessThan(nAfter, nBefore, ...
                'Number of data elements should decrease after removing upcasts.');

            % Verify no remaining data elements have direction='up'
            for k = 1:numel(rsk.data)
                testCase.verifyNotEqual(rsk.data(k).direction, 'up', ...
                    sprintf('data(%d).direction should not be up after removing upcasts.', k));
            end
        end

        function test_RSKcreate_single_char_channel(testCase)
        % A single channel/unit passed as a char (per the docstring) must be
        % accepted and produce exactly one channel. Before the fix, the
        % consistency guard used length() on the char (counting characters,
        % e.g. length('Temperature')=11) and RSKcreate errored out.
            tstamp = [datenum(2022,5,3,0,0,0); ...
                      datenum(2022,5,3,0,0,2); ...
                      datenum(2022,5,3,0,0,4)];
            values = [16.2695; 16.2648; 16.2553];   % single column (one channel)
            channel = 'Temperature';                % char, not cell
            unit = 'degC';                          % char, not cell

            rsk = RSKcreate('tstamp', tstamp, 'values', values, ...
                            'channel', channel, 'unit', unit);

            % Exactly one channel created from the char input.
            testCase.verifyEqual(numel(rsk.channels), 1, ...
                'A single char channel should produce exactly 1 channel.');

            % longName/units must be clean row strings equal to the inputs.
            testCase.verifyEqual(rsk.channels(1).longName, channel, ...
                'longName should equal the char channel name.');
            testCase.verifyEqual(rsk.channels(1).units, unit, ...
                'units should equal the char unit string.');

            % Data should round-trip unchanged.
            testCase.verifyEqual(rsk.data.values, values, ...
                'data.values should match the single-column input.');
            testCase.verifyEqual(rsk.data.tstamp, tstamp, ...
                'data.tstamp should match the input timestamps.');

            % getchannelindex should locate the single char channel.
            idx = getchannelindex(rsk, 'Temperature');
            testCase.verifyEqual(idx, 1, ...
                'getchannelindex should return 1 for the single char channel.');
        end

    end
end
