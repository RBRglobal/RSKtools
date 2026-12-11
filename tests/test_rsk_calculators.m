classdef test_rsk_calculators < matlab.unittest.TestCase
% test_rsk_calculators - Unit tests for RSKtools derive (calculator) functions.
%
% Tests RSKderiveseapressure, RSKderivesalinity, RSKderivedepth,
% RSKderivevelocity, RSKderiveC25, RSKderivesigma, RSKderiveSA,
% RSKderivetheta, RSKderivesoundspeed, RSKderivebuoyancy, RSKderiveBPR,
% RSKderiveA0A, RSKderiveO2, and RSKderiveAPT against golden JSON
% reference data produced by mRSKtools (Python).

    properties (Constant)
        RSK_DIR  = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        DATA_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', 'mRSKtools_data');

        MATLAB_RSK = 'ful_cont_2.18.2_profiling.rsk';
        BPR_RSK    = 'ful_cont_2.18.2_BPR.rsk';
        APT_RSK    = 'ful_cont_2.15.0_APT_cervello.rsk';
    end

    methods (Static)
        function values = getGoldenChannelData(mRSK, channelName)
        % getGoldenChannelData - Extract a column from golden JSON data by channel longName.
        %
        % Searches mRSK.channels for a matching longName and returns the
        % corresponding column from mRSK.data.values.

            idx = [];
            for k = 1:numel(mRSK.channels)
                if strcmp(mRSK.channels(k).longName, channelName)
                    idx = k;
                    break;
                end
            end

            if isempty(idx)
                error('test_rsk_calculators:channelNotFound', ...
                      'Channel "%s" not found in golden JSON.', channelName);
            end

            values = mRSK.data.values(:, idx);
        end
    end

    methods (Test)

        function test_deriveseapressure(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveseapressure.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Sea Pressure');
            chanIdx = getchannelindex(rsk, 'Sea Pressure');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-10);
        end

        function test_derivesalinity(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivesalinity.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Salinity');
            chanIdx = getchannelindex(rsk, 'Salinity');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-6);
        end

        function test_derivedepth(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivedepth(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivedepth.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Depth');
            chanIdx = getchannelindex(rsk, 'Depth');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-2);
        end

        function test_derivevelocity(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivedepth(rsk);
            rsk = RSKderivevelocity(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivevelocity.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Velocity');
            chanIdx = getchannelindex(rsk, 'Velocity');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-3);
        end

        function test_deriveC25(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveC25(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveC25.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Specific Conductivity');
            chanIdx = getchannelindex(rsk, 'Specific Conductivity');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-2);
        end

        function test_derivesigma(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesigma(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivesigma.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Density Anomaly');
            chanIdx = getchannelindex(rsk, 'Density Anomaly');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-3);
        end

        function test_deriveSA(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderiveSA(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveSA.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Absolute Salinity');
            chanIdx = getchannelindex(rsk, 'Absolute Salinity');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-6);
        end

        function test_derivetheta(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivetheta(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivetheta.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Potential Temperature');
            chanIdx = getchannelindex(rsk, 'Potential Temperature');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-6);
        end

        function test_derivesoundspeed(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesoundspeed(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivesoundspeed.json')));
            mValues = testCase.getGoldenChannelData(mRSK, 'Speed of Sound');
            chanIdx = getchannelindex(rsk, 'Speed of Sound');
            rskValues = rsk.data.values(:, chanIdx);

            mask = ~isnan(mValues) & ~isnan(rskValues);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-6);
        end

        function test_derivebuoyancy(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);

            rsk = RSKderivebuoyancy(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderivebuoyancy.json')));

            % Buoyancy Frequency Squared
            mBuoy = testCase.getGoldenChannelData(mRSK, 'Buoyancy Frequency Squared');
            buoyIdx = getchannelindex(rsk, 'Buoyancy Frequency Squared');
            rskBuoy = rsk.data.values(:, buoyIdx);

            mask = ~isnan(mBuoy) & ~isnan(rskBuoy);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskBuoy(mask), mBuoy(mask), 'AbsTol', 1e-6);

            % Stability
            mStab = testCase.getGoldenChannelData(mRSK, 'Stability');
            stabIdx = getchannelindex(rsk, 'Stability');
            rskStab = rsk.data.values(:, stabIdx);

            mask = ~isnan(mStab) & ~isnan(rskStab);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskStab(mask), mStab(mask), 'AbsTol', 1e-6);
        end

        function test_deriveBPR(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.BPR_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveBPR(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveBPR.json')));

            % Compare by column index because the BPR RSK uses 'Period'
            % while the golden JSON uses 'Period1'.
            nChan = numel(mRSK.channels);
            for k = 1:nChan
                goldenName = mRSK.channels(k).longName;
                mValues = mRSK.data.values(:, k);
                rskValues = rsk.data.values(:, k);

                testCase.verifyEqual(rskValues, mValues, ...
                    sprintf('BPR channel %d ("%s") should match exactly.', k, goldenName));
            end
        end

        function test_deriveBPR_idempotent(testCase)
        % Regression: calling RSKderiveBPR repeatedly must re-derive in place,
        % not accumulate BPR pressure2/3, ... channels on the same RSK.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.BPR_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveBPR(rsk);
            nAfterOne = numel(rsk.channels);
            rsk = RSKderiveBPR(rsk);
            rsk = RSKderiveBPR(rsk);
            testCase.verifyEqual(numel(rsk.channels), nAfterOne, ...
                'RSKderiveBPR must re-derive in place, not accumulate channels.');
            names = {rsk.channels.longName};
            bpr = sort(names(contains(names, 'BPR pressure')));
            testCase.verifyEqual(bpr, {'BPR pressure1', 'BPR pressure2'}, ...
                'Repeated RSKderiveBPR must keep the same BPR pressure channels.');
        end

        function test_deriveA0A(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.BPR_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveBPR(rsk);
            rsk = RSKderiveA0A(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveA0A.json')));

            % Compare by column index because the BPR RSK uses 'Period'
            % while the golden JSON uses 'Period1'.
            nChan = numel(mRSK.channels);
            for k = 1:nChan
                goldenName = mRSK.channels(k).longName;
                mValues = mRSK.data.values(:, k);
                rskValues = rsk.data.values(:, k);

                mask = ~isnan(mValues) & ~isnan(rskValues);
                testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-4, ...
                    sprintf('A0A channel %d ("%s") should match within tolerance.', k, goldenName));
            end
        end

        function test_deriveO2(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveO2.json')));

            % Derive concentration from measured saturation
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration');
            mConc = testCase.getGoldenChannelData(mRSK, 'Dissolved O22');
            concIdx = getchannelindex(rsk, 'Dissolved O22');
            rskConc = rsk.data.values(:, concIdx);

            mask = ~isnan(mConc) & ~isnan(rskConc);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskConc(mask), mConc(mask), 'AbsTol', 1e-2);

            % Derive saturation from the just-derived concentration.
            % The golden 'Dissolved O2' contains the original measured
            % saturation, so a round-trip (sat->conc->sat) is only
            % approximate; use a looser tolerance (1e-1) as in Python.
            rsk = RSKderiveO2(rsk, 'toDerive', 'saturation');
            mSat = testCase.getGoldenChannelData(mRSK, 'Dissolved O2');
            satIdx = getchannelindex(rsk, 'Dissolved O2');
            rskSat = rsk.data.values(:, satIdx);

            mask = ~isnan(mSat) & ~isnan(rskSat);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(rskSat(mask), mSat(mask), 'AbsTol', 1e-1);
        end

        function test_deriveO2_concentration_rederived_updates_unit(testCase)
        % Re-deriving concentration in another unit must relabel the existing
        % channel, or a saturation derived from it uses the wrong unit factor.
            pairs = {'umol/l', 'ml/l'; 'ml/l', 'mg/l'; 'mg/l', 'umol/l'};
            for k = 1:size(pairs, 1)
                rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
                rsk = RSKreaddata(rsk);
                rsk = RSKderivesalinity(rsk);
                rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', pairs{k, 1});
                rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', pairs{k, 2});
                c = getchannelindex(rsk, 'Dissolved O22');
                testCase.verifyEqual(rsk.channels(c).units, pairs{k, 2}, ...
                    sprintf('%s then %s', pairs{k, 1}, pairs{k, 2}));
            end

            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            satIdx = getchannelindex(rsk, 'Dissolved O2');
            measured = rsk.data.values(:, satIdx);
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'ml/l');
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'umol/l');

            rsk = RSKderiveO2(rsk, 'toDerive', 'saturation');

            % Same round-trip tolerance as test_deriveO2 (Weiss there, Garcia
            % and Gordon back).
            derived = rsk.data.values(:, satIdx);
            mask = isfinite(measured) & isfinite(derived);
            testCase.verifyGreaterThan(sum(mask), 10000);
            testCase.verifyEqual(derived(mask), measured(mask), 'AbsTol', 1e-1);
        end

        function test_deriveO2_concentration_unit_change_needs_every_schedule(testCase)
        % The channel has one unit for all schedules, so changing it for some
        % schedules only would leave the others' values mislabelled.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, 'v300', 'ful_cont_3.0.0_profiling.rsk'));
            rsk = RSKreaddata(rsk);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivesalinity(rsk);
            % This fixture's measured saturation is empty; any value will do.
            satIdx = getchannelindex(rsk, 'Dissolved O22');
            for sid = 1:numel(rsk.dataArrays)
                for ndx = 1:numel(rsk.dataArrays{sid})
                    rsk.dataArrays{sid}(ndx).values(:, satIdx) = 90;
                end
            end
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'umol/l');
            conIdx = getchannelindex(rsk, 'Dissolved O2');
            labels = {rsk.schedules.label};
            before = cellfun(@(d) d(1).values(:, conIdx), rsk.dataArrays, 'UniformOutput', false);
            testCase.verifyTrue(all(cellfun(@(b) any(isfinite(b)), before)));

            unitBefore = rsk.channels(conIdx).units;
            message = '';
            try
                RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'ml/l', 'schedules', labels{2});
            catch e
                message = e.message;
            end
            testCase.verifySubstring(message, 'not selected', ...
                'A unit change for one schedule only must be refused.');

            % The same unit for one schedule, or a new unit for all, is fine.
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'umol/l', 'schedules', labels{2});
            % Same unit: the file's own spelling of the label is kept.
            testCase.verifyEqual(rsk.channels(conIdx).units, unitBefore);
            rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'ml/l');
            testCase.verifyEqual(rsk.channels(conIdx).units, 'ml/l');
        end

        function test_deriveAPT(testCase)
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.APT_RSK));
            rsk = RSKreaddata(rsk);

            % Coefficients from the Paroscientific triax accelerometer configuration sheet
            AccelerationCoefficients = [ ...
                166.34824076,  156.24548496, -163.35657396; ...
                 -5.328037,    -17.1992,       12.40078;    ...
               -261.0626,     -342.8823,      215.658;      ...
                  0.03088299,    0.03029925,     0.03331123; ...
                  0,             0,              0;           ...
                 29.04551984,   29.65519865,    29.19887879; ...
                 -0.291685,      1.094704,       0.276486;   ...
                 24.50986,      31.78739,       30.48166;    ...
                  0,             0,              0;           ...
                  0,             0,              0];

            AlignmentCoefficients = [ ...
                1.00024800955343, -0.00361697821901, -0.01234855907175; ...
               -0.00361697821901,  1.0000227853442,  -0.00151293870726; ...
               -0.01234855907175,  0.00151293870726,  1.00023181988111];

            TemperatureCoefficients = [ ...
                   5.795742,    5.795742,    5.795742; ...
                -3938.81,    -3938.684,   -3938.464;   ...
                -9953.514,   -9947.209,   -9962.304;   ...
                   0,            0,           0];

            rsk = RSKderiveAPT(rsk, ...
                'AlignmentCoefficients', AlignmentCoefficients, ...
                'TemperatureCoefficients', TemperatureCoefficients, ...
                'AccelerationCoefficients', AccelerationCoefficients);

            mRSK = jsondecode(fileread(fullfile(testCase.DATA_DIR, 'RSKderiveAPT.json')));

            % Golden channel names differ from MATLAB names (e.g.,
            % 'X acceleration' vs 'X axis acceleration'), so compare by
            % position: the last 4 columns in both golden and RSK are the
            % derived APT channels.
            goldenNames = { ...
                'X acceleration', ...
                'Y acceleration', ...
                'Z acceleration', ...
                'APT temperature'};
            nGolden = numel(mRSK.channels);
            nChan = numel(rsk.channels);
            for k = 1:numel(goldenNames)
                mValues = mRSK.data.values(:, nGolden - numel(goldenNames) + k);
                rskValues = rsk.data.values(:, nChan - numel(goldenNames) + k);

                mask = ~isnan(mValues) & ~isnan(rskValues);
                testCase.verifyEqual(rskValues(mask), mValues(mask), 'AbsTol', 1e-8, ...
                    sprintf('APT channel "%s" should match within tolerance.', goldenNames{k}));
            end
        end

        function test_deriveSA_persample_latlon(testCase)
        % Regression for getGeo: a per-sample latitude/longitude vector (one
        % value per sample) must be applied in full, not collapsed to a single
        % value indexed by the cast number. Before the fix, getGeo returned
        % latitude(ndx) for any vector, so an N-length lat/lon collapsed to
        % latitude(1) for this single continuous cast.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);

            n = size(rsk.dataArrays{1}(1).values, 1);
            Scol  = getchannelindex(rsk, 'Salinity');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            S  = rsk.dataArrays{1}(1).values(:, Scol);
            SP = rsk.dataArrays{1}(1).values(:, SPcol);

            % Per-sample coordinates that vary strongly across the cast so the
            % full vector gives a measurably different answer than any single
            % collapsed coordinate.
            lat = linspace(-60, 60, n)';
            lon = linspace(-150, 150, n)';

            % Oracles computed directly from TEOS-10.
            SA_full   = gsw_SA_from_SP(S, SP, lon, lat);       % correct: full vector
            SA_scalar = gsw_SA_from_SP(S, SP, lon(1), lat(1)); % buggy: collapsed to first

            rsk = RSKderiveSA(rsk, 'latitude', lat, 'longitude', lon);
            SAcol = getchannelindex(rsk, 'Absolute Salinity');
            SA_out = rsk.data.values(:, SAcol);

            mask = ~isnan(SA_out) & ~isnan(SA_full);
            testCase.verifyGreaterThan(sum(mask), 10000);

            % The two oracles must actually differ, otherwise the test would be
            % vacuous (guards against a fixture with constant geography).
            testCase.verifyGreaterThan( ...
                max(abs(SA_full(mask) - SA_scalar(mask))), 1e-3);

            % After the fix, output matches the full per-sample vector exactly...
            testCase.verifyEqual(SA_out(mask), SA_full(mask), 'AbsTol', 1e-9);
            % ...and is NOT the collapsed single-coordinate result.
            testCase.verifyGreaterThan( ...
                max(abs(SA_out(mask) - SA_scalar(mask))), 1e-3);
        end

        function test_derivebuoyancy_latitude_per_cast(testCase)
        % Regression for the per-cast latitude leak in RSKderivebuoyancy: a
        % value resolved from the first cast used to persist into every later
        % cast. Here each cast carries its OWN stored latitude (no explicit
        % 'latitude' input), so each cast must derive with its own. We use
        % RSKderivebuoyancy's trusted explicit-latitude override path as the
        % oracle (it is identical before/after the fix), so this test needs no
        % re-implementation of the gsw internals.
            rsk = RSKopen(fullfile(testCase.RSK_DIR, testCase.MATLAB_RSK));
            rsk = RSKreaddata(rsk);
            rsk = RSKreadprofiles(rsk);
            rsk = RSKderivesalinity(rsk);
            rsk = RSKderiveseapressure(rsk);

            % Assign a distinct latitude to each cast directly on the
            % schedule's data array, so gravity (hence Stability) differs
            % measurably between casts. Use an ASYMMETRIC range (0..80, not
            % -80..80): gravity depends on sin^2(latitude), so +/-lat are
            % indistinguishable and would make the first/last casts identical.
            castidx = getdataindex(rsk, 'scheduleId', 1);
            nCast = numel(castidx);
            testCase.assumeGreaterThan(nCast, 1, 'Need >1 cast for this test.');
            latPerCast = linspace(0, 80, nCast);
            for k = 1:nCast
                rsk.dataArrays{1}(castidx(k)).latitude = latPerCast(k);
            end

            % (a) Per-cast resolution: no explicit latitude -> each cast uses
            %     its own stored latitude.
            rPerCast = RSKderivebuoyancy(rsk);
            % (b) Oracle for the LAST cast: force ALL casts to the last cast's
            %     latitude via the explicit override (trusted path).
            rLast = RSKderivebuoyancy(rsk, 'latitude', latPerCast(end));
            % (c) Counter-oracle: force ALL casts to the FIRST cast's latitude,
            %     which is exactly what the buggy leak produced for the last cast.
            rFirst = RSKderivebuoyancy(rsk, 'latitude', latPerCast(1));

            STcol   = getchannelindex(rPerCast, 'Stability');
            lastNdx = castidx(end);
            stPerCast = rPerCast.dataArrays{1}(lastNdx).values(:, STcol);
            stLast    = rLast.dataArrays{1}(lastNdx).values(:, STcol);
            stFirst   = rFirst.dataArrays{1}(lastNdx).values(:, STcol);

            okLast  = ~isnan(stPerCast) & ~isnan(stLast);
            okFirst = ~isnan(stPerCast) & ~isnan(stFirst);
            testCase.verifyGreaterThan(sum(okLast), 100, 'Need enough valid samples.');

            % Sanity: first- vs last-cast latitude gives measurably different
            % Stability, so the test is not vacuous.
            testCase.verifyGreaterThan( ...
                max(abs(stLast(okLast) - stFirst(okLast))), 0, ...
                'First- vs last-cast latitude should change Stability.');

            % After the fix: the last cast uses its OWN (last) latitude.
            testCase.verifyEqual(stPerCast(okLast), stLast(okLast), 'AbsTol', 1e-9, ...
                'Last cast Stability must use its own latitude, not the first cast latitude.');

            % And it must NOT equal the leaked (first-cast latitude) result.
            testCase.verifyGreaterThan( ...
                max(abs(stPerCast(okFirst) - stFirst(okFirst))), 1e-12, ...
                'Last cast Stability must differ from the first-cast-latitude (leaked) result.');
        end

    end
end
