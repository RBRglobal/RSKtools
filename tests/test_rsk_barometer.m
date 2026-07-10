classdef test_rsk_barometer < matlab.unittest.TestCase
% test_rsk_barometer - Unit tests for the RSKTOOLS-465 barometric correction.
%
% Covers RSKimportbarometer (all four source shapes), nearest-reading tail
% filling, EXCLUSION-region filtering, marine/source eligibility rejections,
% RSKderiveseapressure barometer auto-apply, RSKremovebarometer round-trips,
% v2 (2.18.2 full) support with the RSK2RSK byproduct export, and the
% RSK2RSKFULL barometer writer.
% Mirrors the pyRSKtools suite (tests/test_rsk_barometer.py) on the shared
% fixtures, so the asserted values (2454 rows, 10.0743/10.0732 tails, ...)
% are identical.
%
% Mechanics notes:
%   - RSKwarning prints via disp, so warnings are asserted by capturing
%     stdout with evalc.
%   - RSKerror throws via error() without an identifier, so errors are
%     asserted with try/catch + message fragments (same convention as
%     test_rsk_v300's RSK2RSK rejection test).
%   - SQLite assertions on fixture copies and writer outputs go through
%     RSKsqlite (the public mksqlite wrapper test_rsk_v300 already uses).
%   - Tests cannot call private/ helpers (datenum2rsktime,
%     readoffsetfromutcms), so native milliseconds are recomputed as
%     round(86400000*(tstamp - datenum('01-Jan-1970'))) and the marine UTC
%     offset is derived from the public parameterKeys OFFSET_FROM_UTC entry
%     (-4.0 on the marine fixture -> +14400000 ms).

    properties (Constant)
        RSK_DIR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools');
        % Marine target, schema 3.2.0 full, schedules sch_Pressure (2454
        % samples) + sch_RBRcoda_chl-a (19627 samples).
        MARINE_PRE = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'RSK-13583-pre-barometer.rsk');
        % 2026-05-22 Ruskin export of MARINE_PRE with the CSV barometer
        % applied, schema 3.3.0.
        GOLDEN = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'RSK-13583-golden.rsk');
        % Mensor barometer source, schema 3.2.0 EPdesktop, 421 samples.
        BAROMETER_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'RBRbarometer_partial.rsk');
        BAROMETER_CSV = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'csv', 'barometer-partial.csv');
        % Schema 2.18.2 full, single schedule, non-derived pres24 channel.
        V2_FULL_RSK = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'ful_cont_2.18.2_profiling.rsk');
        % --- RSKTOOLS-465 real Ruskin goldens (corrected by Ruskin 2.26) ---
        % SL4 = RBRsolo Gen4 (v3 path); SL3 = Gen3 (v2 path). Each set carries
        % the marine deployment to correct, Ruskin's corrected output, and the
        % barometer source (3.2.0 full, with EXCLUSION regions).
        SL4_UNC = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl4_uncorrected_full_3.3.0.rsk');
        SL4_COR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl4_corrected_full_3.3.0.rsk');
        SL4_SRC = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl4_source_full_3.2.0.rsk');
        SL3_UNC = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl3_uncorrected_EPd_2.18.2.rsk');
        SL3_COR = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl3_corrected_EPd_2.19.0.rsk');  % schema 2.19.0 (no reader yet)
        SL3_SRC = fullfile(fileparts(mfilename('fullpath')), 'rsks', 'rsktools', ...
            'baro_sl3_source_full_3.2.0.rsk');
    end

    properties
        OutputDir
    end

    methods (TestMethodSetup)
        function createTempDir(testCase)
            testCase.OutputDir = tempname;
            mkdir(testCase.OutputDir);
        end
    end

    methods (TestMethodTeardown)
        function removeTempDir(testCase)
            if isfolder(testCase.OutputDir)
                rmdir(testCase.OutputDir, 's');
            end
        end
    end

    methods (Test)

        %% ===== Import sources =====

        function test_import_rsk_source(testCase)
        % .rsk source: metadata from the source instrument, one barometerData
        % row per marine sample of the corrected schedule, partial-overlap
        % tails holding the source's first/last readings.
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_RSK);

            testCase.verifyFalse(isempty(rsk.barometer), ...
                'Import from an RSK source should populate RSK.barometer.');
            testCase.verifyEqual(rsk.barometer.serialId, '0', ...
                'serialId should be the source instrument serial.');
            testCase.verifyEqual(rsk.barometer.name, 'mensor.612676.Barometer', ...
                'name should be the source instrument model.');
            testCase.verifyEqual(rsk.barometer.sourceFile, testCase.BAROMETER_RSK, ...
                'sourceFile should be the source path.');

            applied = rsk.barometerData.pressure;
            testCase.verifyEqual(numel(applied), 2454, ...
                'One barometerData row per sample of the corrected schedule.');
            testCase.verifyEqual(applied(1), 10.0743, 'AbsTol', 1e-4, ...
                'Pre-tail should hold the source''s first reading (10.0743).');
            testCase.verifyEqual(applied(end), 10.0732, 'AbsTol', 1e-4, ...
                'Post-tail should hold the source''s last reading (10.0732).');
            testCase.verifyGreaterThan(numel(unique(applied)), 2, ...
                'A partial overlap should yield varying in-overlap values.');
        end

        function test_import_csv_source(testCase)
        % .csv source: name is the CSV filename, no serial, same applied
        % series as the RSK source (the CSV carries the same readings).
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_CSV);

            testCase.verifyEqual(rsk.barometer.name, 'barometer-partial.csv', ...
                'CSV source name should be the file name.');
            testCase.verifyTrue(isempty(rsk.barometer.serialId), ...
                'CSV source has no instrument serial.');

            applied = rsk.barometerData.pressure;
            testCase.verifyEqual(numel(applied), 2454, ...
                'One barometerData row per sample of the corrected schedule.');
            testCase.verifyTrue(all(isfinite(applied)), ...
                'Tails are filled with the closest reading: all values finite.');
            testCase.verifyEqual(applied(1), 10.0743, 'AbsTol', 1e-9, ...
                'Pre-tail should hold the CSV''s first reading.');
            testCase.verifyEqual(applied(end), 10.0732, 'AbsTol', 1e-9, ...
                'Post-tail should hold the CSV''s last reading.');
        end

        function test_csv_source_tz_offset_shifts_applied_series(testCase)
        % RSKTOOLS-482: sourceTzOffsetHours must be honored for a CSV source. A
        % naive CSV timestamp (no tz suffix) is interpreted in the source tz, so
        % a source offset shifts it in UTC and changes the per-marine-sample
        % interpolation -> the applied series must differ from the no-offset
        % (UTC) case. Uses a self-made naive-timestamp ramp CSV spanning the
        % marine day (the shipped fixture uses explicit-Z timestamps, which
        % correctly ignore the offset). parsebarometercsv is private and not
        % callable from a test; this drives the public path. The exact
        % naive->UTC arithmetic is unit-tested in the pyRSKtools sibling.
            csvPath = fullfile(testCase.OutputDir, 'naive_ramp.csv');
            fid = fopen(csvPath, 'w');
            fprintf(fid, 'timestamp,pressure_dbar\n');
            % Hourly naive timestamps across the marine day (marine data is
            % 2026-03-19 ~20:02-20:12 UTC) with a time-varying pressure ramp.
            for hh = 0:23
                fprintf(fid, '2026-03-19T%02d:00:00,%.4f\n', hh, 10.00 + 0.01 * hh);
            end
            fclose(fid);

            rsk0 = openmarine(testCase.MARINE_PRE);
            rsk0 = RSKimportbarometer(rsk0, csvPath);                     % naive -> UTC
            applied0 = rsk0.barometerData.pressure;

            rsk1 = openmarine(testCase.MARINE_PRE);
            rsk1 = RSKimportbarometer(rsk1, csvPath, 'sourceTzOffsetHours', 2);  % naive -> UTC-2h
            applied1 = rsk1.barometerData.pressure;

            testCase.verifyFalse(isequaln(applied0, applied1), ...
                'A +2 h source offset on a naive-timestamp CSV should change the applied series.');
        end

        function test_import_matrix_source(testCase)
        % Nx2 matrix source [utc_ms dbar]: covering constant source applies
        % the constant everywhere; no serial/name/sourceFile metadata.
            rsk = openmarine(testCase.MARINE_PRE);
            src = coveringmatrix(rsk, 10.10);
            rsk = RSKimportbarometer(rsk, src);

            testCase.verifyTrue(isempty(rsk.barometer.serialId), ...
                'Matrix source has no serialId.');
            testCase.verifyTrue(isempty(rsk.barometer.name), ...
                'Matrix source has no name.');
            testCase.verifyTrue(isempty(rsk.barometer.sourceFile), ...
                'Matrix source has no sourceFile.');
            testCase.verifyGreaterThan(rsk.barometer.importTimestamp, 0, ...
                'importTimestamp should be populated.');

            applied = rsk.barometerData.pressure;
            testCase.verifyEqual(numel(applied), 2454, ...
                'One barometerData row per sample of the corrected schedule.');
            testCase.verifyLessThanOrEqual(max(abs(applied - 10.10)), 1e-9, ...
                'A covering constant source should apply the constant everywhere.');
        end

        function test_import_samersk_channel(testCase)
        % Same-RSK channel source: self-correction with the RSK's own
        % Pressure channel makes sea pressure ~= 0 over the whole range.
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, 'Pressure');

            testCase.verifyEqual(rsk.barometer.name, 'Pressure', ...
                'Same-RSK source name should be the channel longName.');
            testCase.verifyEqual(rsk.barometer.serialId, ...
                num2str(rsk.instruments.serialID), ...
                'Same-RSK source serial should be this instrument''s serial.');
            testCase.verifyTrue(isempty(rsk.barometer.sourceFile), ...
                'Same-RSK source has no sourceFile.');

            rsk = RSKderiveseapressure(rsk);
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            sp = rsk.dataArrays{1}.values(:, SPcol);
            testCase.verifyLessThanOrEqual(max(abs(sp)), 1e-9, ...
                'Self-correction should zero out sea pressure on the corrected schedule.');
        end

        %% ===== Tails =====

        function test_tail_filling(testCase)
        % Tails hold the nearest source reading constant: pre-tail == first
        % source reading, post-tail == last. Expectations are read straight
        % from the source fixture (its setting table is empty, offset 0, so
        % its native timestamps are already true UTC ms).
            RSKsqlite('open', testCase.BAROMETER_RSK);
            first = RSKsqlite('SELECT timestamp, channel01 FROM data ORDER BY timestamp LIMIT 1');
            last = RSKsqlite('SELECT timestamp, channel01 FROM data ORDER BY timestamp DESC LIMIT 1');
            RSKsqlite('close');

            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_RSK);

            pre = rsk.barometerData.pressure(rsk.barometerData.tstamp_ms < first.timestamp);
            post = rsk.barometerData.pressure(rsk.barometerData.tstamp_ms > last.timestamp);
            testCase.verifyGreaterThan(numel(pre), 0, ...
                'Expected marine samples before the overlap.');
            testCase.verifyGreaterThan(numel(post), 0, ...
                'Expected marine samples after the overlap.');
            testCase.verifyTrue(all(pre == first.channel01), ...
                'Pre-tail should hold the source''s first reading exactly.');
            testCase.verifyTrue(all(post == last.channel01), ...
                'Post-tail should hold the source''s last reading exactly.');
        end

        function test_no_barometer_regions(testCase)
        % Ruskin no longer writes CORRECTED/UNCORRECTED region rows on
        % barometer correction (clarified 2026-06-15); RSKimportbarometer must
        % add none.
            rsk = openmarine(testCase.MARINE_PRE);
            testCase.verifyFalse(isfield(rsk, 'region') && ~isempty(rsk.region), ...
                'Fixture sanity: the marine fixture starts with no regions.');
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_RSK);
            if isfield(rsk, 'region') && ~isempty(rsk.region)
                baro = rsk.region(ismember({rsk.region.type}, {'CORRECTED', 'UNCORRECTED'}));
                testCase.verifyEmpty(baro, ...
                    'No CORRECTED/UNCORRECTED region rows should be written.');
            end
        end

        function test_exclusion_regions(testCase)
        % Source samples inside an EXCLUSION region of the source RSK are
        % dropped before interpolation. Poison a mid-series window with
        % 99.9 dbar AND mark it EXCLUSION on a temp copy: if the filter ran,
        % no applied value is pulled toward the poison.
            tmprsk = fullfile(testCase.OutputDir, 'barometer-exclusion.rsk');
            copyfile(testCase.BAROMETER_RSK, tmprsk);

            RSKsqlite('open', tmprsk);
            ts = RSKsqlite('SELECT timestamp FROM data ORDER BY timestamp');
            tlo = ts(101).timestamp;   % mid-series window (rows 101..201)
            thi = ts(201).timestamp;
            RSKsqlite(sprintf( ...
                'UPDATE data SET channel01 = 99.9 WHERE timestamp BETWEEN %.0f AND %.0f', ...
                tlo, thi));
            RSKsqlite(sprintf( ...
                ['INSERT INTO region (datasetId, type, tstamp1, tstamp2, label, ' ...
                 'description, collapsed) VALUES (1, ''EXCLUSION'', %.0f, %.0f, ' ...
                 '''Exclusion'', '''', 0)'], tlo, thi));
            RSKsqlite('close');

            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, tmprsk);

            % Guard against a vacuous pass: marine samples actually fall
            % strictly inside the excluded window (source ts are true UTC ms,
            % same timebase as barometerData.tstamp_ms).
            inside = rsk.barometerData.tstamp_ms > tlo & rsk.barometerData.tstamp_ms < thi;
            testCase.verifyGreaterThan(sum(inside), 0, ...
                'Expected marine samples inside the excluded window.');
            testCase.verifyLessThan(max(rsk.barometerData.pressure), 50.0, ...
                'Excluded (poisoned) source samples must not reach the interpolation.');
        end

        %% ===== Warnings + errors =====

        function test_no_overlap_error(testCase)
        % Ruskin RSK-14007 (clarified 2026-06-15): a disjoint source is
        % rejected outright -- RSKimportbarometer errors and nothing is
        % attached.
            rsk = openmarine(testCase.MARINE_PRE);
            offsetms = marineoffsetms(rsk);
            nat = nativems(rsk.dataArrays{1}.tstamp);
            % Matrix source entirely BEFORE the marine range, constant 9.9 dbar.
            srcutc = [min(nat) + offsetms - 1000000000; ...
                      min(nat) + offsetms - 900000000];
            src = [srcutc [9.9; 9.9]];

            msg = errormessage(@() RSKimportbarometer(rsk, src));
            testCase.verifyTrue(contains(msg, 'does not overlap'), ...
                'A disjoint source must raise the no-overlap error.');
            % rsk is unchanged by the failed call: nothing attached.
            testCase.verifyTrue(~isfield(rsk, 'barometer') || isempty(rsk.barometer), ...
                'No barometer should be attached after a rejected import.');
        end

        function test_single_schedule_warning(testCase)
        % With a second pressure-bearing schedule fabricated, the import
        % corrects only the first and warns, naming the corrected schedule.
            rsk = openmarine(testCase.MARINE_PRE);
            n = numel(rsk.schedules);
            rsk.schedules(n+1) = rsk.schedules(1);
            rsk.schedules(n+1).scheduleID = 99;
            rsk.schedules(n+1).label = 'sch_Pressure2';
            rsk.dataArrays{n+1} = rsk.dataArrays{1};
            rsk.scheduleNumber = numel(rsk.schedules);

            src = coveringmatrix(rsk, 10.10);
            out = evalc('rsk = RSKimportbarometer(rsk, src);');

            testCase.verifyTrue(contains(out, 'Multiple pressure-bearing schedules'), ...
                'A second pressure schedule should fire the single-schedule warning.');
            testCase.verifyTrue(contains(out, '''sch_Pressure'''), ...
                'The warning should name the corrected schedule.');
            testCase.verifyEqual(numel(rsk.barometerData.pressure), 2454, ...
                'barometerData covers ONLY the first pressure schedule''s samples.');
        end

        %% ===== Eligibility =====

        function test_reimport_blocked(testCase)
        % A second import on the same RSK errors and points at
        % RSKremovebarometer.
            rsk = openmarine(testCase.MARINE_PRE);
            src = coveringmatrix(rsk, 10.10);
            rsk = RSKimportbarometer(rsk, src);

            msg = errormessage(@() RSKimportbarometer(rsk, src));
            testCase.verifyTrue(contains(msg, 'already attached'), ...
                'Re-import must be blocked while a barometer is attached.');
            testCase.verifyTrue(contains(msg, 'RSKremovebarometer'), ...
                'The error should direct the user to RSKremovebarometer.');
        end

        function test_marine_eligibility(testCase)
        % Marine taxonomy (spec section 2): 3.0.0/3.1.0 are RC-only, 2.x older
        % than 2.18.2 predate the Gen3 backport, and 2.18.2/2.19.0 require
        % dbType full/live/EPdesktop. Exercised by swapping dbInfo on the struct.
            rsk = openmarine(testCase.MARINE_PRE);
            src = [0 10.1; 1000 10.1];   % never reached: validation errors first

            r1 = rsk;
            r1.dbInfo(1).version = '3.0.0';
            msg = errormessage(@() RSKimportbarometer(r1, src));
            testCase.verifyTrue(contains(msg, 'RC-only'), ...
                '3.0.0 must be rejected as an RC-only schema.');

            r2 = rsk;
            r2.dbInfo(1).version = '2.16.0';
            msg = errormessage(@() RSKimportbarometer(r2, src));
            testCase.verifyTrue(contains(msg, 'predates the Gen3 backport'), ...
                '2.16.0 must be rejected as predating the backport.');

            r3 = rsk;
            r3.dbInfo(1).version = '2.18.2';
            r3.dbInfo(1).type = 'EP';   % instrument-internal; not full/live/EPdesktop
            msg = errormessage(@() RSKimportbarometer(r3, src));
            testCase.verifyTrue(contains(msg, 'requires dbType full/live/EPdesktop'), ...
                '2.18.2 marine targets require dbType full/live/EPdesktop.');
        end

        function test_source_eligibility(testCase)
        % Source RSKs below 3.2.0 (other than 2.18.2 full/live/EPdesktop)
        % are rejected. RSKimportbarometer takes path sources only, so the
        % swap happens on a temp copy's dbInfo table.
            tmprsk = fullfile(testCase.OutputDir, 'barometer-v300.rsk');
            copyfile(testCase.BAROMETER_RSK, tmprsk);
            RSKsqlite('open', tmprsk);
            RSKsqlite('UPDATE dbInfo SET version=''3.0.0''');
            RSKsqlite('close');

            rsk = openmarine(testCase.MARINE_PRE);
            msg = errormessage(@() RSKimportbarometer(rsk, tmprsk));
            testCase.verifyTrue(contains(msg, 'not an eligible barometer source'), ...
                'A 3.0.0 source must be rejected.');
            testCase.verifyTrue(contains(msg, '3.0.0'), ...
                'The rejection should name the offending schema version.');
        end

        %% ===== Derive =====

        function test_derive_auto_apply(testCase)
        % With patm omitted and a barometer attached, deriveseapressure
        % subtracts the per-sample applied patm: sea pressure equals
        % pressure minus the barometerData series, exactly (the join is by
        % true UTC ms; barometerData rows are in marine sample order).
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_RSK);
            rsk = RSKderiveseapressure(rsk);

            Pcol = getchannelindex(rsk, 'Pressure');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            p = rsk.dataArrays{1}.values(:, Pcol);
            sp = rsk.dataArrays{1}.values(:, SPcol);
            err = max(abs(sp - (p - rsk.barometerData.pressure)));
            testCase.verifyLessThan(err, 1e-12, ...
                'Sea pressure should equal pressure minus the applied patm.');
        end

        function test_derive_explicit_patm_bypass(testCase)
        % An explicit patm bypasses the attached barometer entirely.
            rsk = openmarine(testCase.MARINE_PRE);
            src = coveringmatrix(rsk, 10.10);
            rsk = RSKimportbarometer(rsk, src);
            rsk = RSKderiveseapressure(rsk, 'patm', 10.1);

            Pcol = getchannelindex(rsk, 'Pressure');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            p = rsk.dataArrays{1}.values(:, Pcol);
            sp = rsk.dataArrays{1}.values(:, SPcol);
            testCase.verifyLessThan(max(abs(sp - (p - 10.1))), 1e-12, ...
                'Explicit patm should be subtracted, not the barometer values.');
        end

        function test_derive_uncorrected_schedule_not_all_nan(testCase)
        % RSKTOOLS-482: a second pressure-bearing schedule the barometer does
        % not cover (its samples are absent from barometerData) must fall back
        % to constant atmospheric pressure, not produce all-NaN sea pressure.
            rsk = openmarine(testCase.MARINE_PRE);
            n = numel(rsk.schedules);
            rsk.schedules(n+1) = rsk.schedules(1);
            rsk.schedules(n+1).scheduleID = 99;
            rsk.schedules(n+1).label = 'sch_Pressure2';
            rsk.dataArrays{n+1} = rsk.dataArrays{1};
            % Shift the clone's timestamps +1 h so none match barometerData
            % (which is built from the first pressure schedule only).
            rsk.dataArrays{n+1}.tstamp = rsk.dataArrays{n+1}.tstamp + 1/24;
            rsk.scheduleNumber = numel(rsk.schedules);

            src = coveringmatrix(rsk, 10.10);
            evalc('rsk = RSKimportbarometer(rsk, src);');
            rsk = RSKderiveseapressure(rsk);

            Pcol  = getchannelindex(rsk, 'Pressure');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            sp1   = rsk.dataArrays{1}.values(:, SPcol);
            spC   = rsk.dataArrays{n+1}.values(:, SPcol);
            pC    = rsk.dataArrays{n+1}.values(:, Pcol);
            testCase.verifyTrue(all(isfinite(sp1)), ...
                'Corrected schedule sea pressure must be finite.');
            finiteP = isfinite(pC);
            testCase.verifyTrue(any(finiteP), 'Clone must carry finite pressure.');
            testCase.verifyTrue(all(isfinite(spC(finiteP))), ...
                'Uncorrected pressure schedule must fall back to constant patm, not all-NaN.');
        end

        %% ===== Remove =====

        function test_remove_roundtrip(testCase)
        % import -> derive -> remove restores every count to baseline and
        % re-derives sea pressure with the instrument's ATMOSPHERE parameter
        % (a float32-rounded value: compare against the parameterKeys value,
        % not a literal); pre-existing depth is recomputed, not left stale.
            rsk = openmarine(testCase.MARINE_PRE);

            % Baselines (also fixture sanity, mirroring the Python suite).
            nSch = numel(rsk.schedules);
            nCg = numel(rsk.channelGroups);
            nCgc = numel(rsk.channelGroupChannels);
            nScg = numel(rsk.scheduleChannelGroups);
            nIc = numel(rsk.instrumentChannels);
            nCh = numel(rsk.channels);
            testCase.verifyEqual([nSch nCg nCgc nScg nIc], [2 2 4 2 4], ...
                'Fixture sanity: baseline schedule/channelGroup/instrumentChannel counts.');
            Pcol = getchannelindex(rsk, 'Pressure');
            rawP = rsk.dataArrays{1}.values(:, Pcol);

            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_RSK);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKremovebarometer(rsk);

            testCase.verifyTrue(isempty(rsk.barometer) && isempty(rsk.barometerData), ...
                'Remove should clear barometer and barometerData.');
            testCase.verifyEqual(numel(rsk.schedules), nSch, 'Schedule count back to baseline.');
            testCase.verifyEqual(numel(rsk.dataArrays), nSch, 'dataArrays back to baseline.');
            testCase.verifyEqual(numel(rsk.channelGroups), nCg, 'channelGroups back to baseline.');
            testCase.verifyEqual(numel(rsk.channelGroupChannels), nCgc, ...
                'channelGroupChannels back to baseline.');
            testCase.verifyEqual(numel(rsk.scheduleChannelGroups), nScg, ...
                'scheduleChannelGroups back to baseline.');
            testCase.verifyEqual(numel(rsk.instrumentChannels), nIc, ...
                'instrumentChannels back to baseline.');
            testCase.verifyEqual(numel(rsk.channels), nCh, 'Channel count back to baseline.');
            testCase.verifyFalse(any(strcmp({rsk.channels.shortName}, 'pres002')), ...
                'pres002 channel removed.');
            testCase.verifyFalse(any(strcmp({rsk.schedules.label}, 'sch_patm')), ...
                'sch_patm schedule removed.');
            testCase.verifyTrue(~isfield(rsk, 'region') || isempty(rsk.region) || ...
                ~any(ismember({rsk.region.type}, {'CORRECTED', 'UNCORRECTED'})), ...
                'CORRECTED/UNCORRECTED regions removed.');

            % Sea pressure re-derived with the instrument ATMOSPHERE parameter.
            atmrow = find(strcmpi({rsk.parameterKeys.key}, 'ATMOSPHERE'), 1);
            patm = str2double(rsk.parameterKeys(atmrow).value);
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            sp = rsk.dataArrays{1}.values(:, SPcol);
            testCase.verifyLessThan(max(abs(sp - (rawP - patm))), 1e-12, ...
                'Sea pressure re-derived with the constant ATMOSPHERE parameter.');

            % Pre-existing depth recomputed from the refreshed sea pressure.
            Dcol = getchannelindex(rsk, 'Depth');
            testCase.verifyTrue(all(isfinite(rsk.dataArrays{1}.values(:, Dcol))), ...
                'Pre-existing depth should be re-derived, not left stale/NaN.');
        end

        function test_remove_noop(testCase)
        % removebarometer on a fresh RSK (nothing attached) must not error.
            rsk = RSKopen(testCase.MARINE_PRE);
            testCase.verifyTrue(isempty(rsk.barometer), ...
                'Fixture sanity: no barometer on the pre-barometer fixture.');
            rsk = RSKremovebarometer(rsk);   % must not raise
            testCase.verifyTrue(isempty(rsk.barometer), ...
                'Barometer stays empty after a no-op removal.');
        end

        %% ===== v2 (2.18.2 full) =====

        function test_v2_import_export(testCase)
        % v2 marine target: the correction is in-memory. The import adds the
        % pres002 channel but NO sch_patm schedule; the RSK2RSK (EPdesktop)
        % export now persists the barometer/barometerData tables and bumps the
        % schema to 2.19.0 (Ruskin's v2 barometer bump).
            rsk = openmarine(testCase.V2_FULL_RSK);
            src = coveringmatrix(rsk, 10.10);
            rsk = RSKimportbarometer(rsk, src);

            testCase.verifyTrue(any(strcmp({rsk.channels.shortName}, 'pres002')), ...
                'v2 import should add the pres002 channel.');
            testCase.verifyEqual(numel(rsk.schedules), 1, ...
                'v2 keeps the single-schedule model (no sch_patm).');
            testCase.verifyEqual(numel(rsk.dataArrays), 1, ...
                'v2 adds no sch_patm dataArray.');
            atmCol = getchannelindex(rsk, 'Atmospheric pressure');
            testCase.verifyLessThanOrEqual( ...
                max(abs(rsk.dataArrays{1}.values(:, atmCol) - 10.10)), 1e-9, ...
                'The applied patm lives as the pres002 column on the lone data array.');

            rsk = RSKderiveseapressure(rsk);
            nBaroData = numel(rsk.barometerData.pressure);

            newfile = RSK2RSK(rsk, 'outputdir', testCase.OutputDir, 'suffix', 'v2barom');

            outpath = fullfile(testCase.OutputDir, newfile);
            RSKsqlite('open', outpath);
            tnames = RSKsqlite('SELECT name FROM sqlite_master WHERE type=''table''');
            shorts = RSKsqlite('SELECT shortName FROM channels');
            nbaro = RSKsqlite('SELECT COUNT(*) AS n FROM barometer');
            nbdata = RSKsqlite('SELECT COUNT(*) AS n FROM barometerData');
            dbv = RSKsqlite('SELECT version FROM dbInfo');
            nBaroRegions = RSKsqlite(['SELECT COUNT(*) AS n FROM region WHERE ' ...
                                      'type IN (''CORRECTED'', ''UNCORRECTED'')']);
            RSKsqlite('close');

            testCase.verifyTrue(all(ismember({'barometer', 'barometerData'}, {tnames.name})), ...
                'The EPdesktop output must carry the barometer/barometerData tables.');
            testCase.verifyEqual(nbaro.n, 1, 'One barometer row written.');
            testCase.verifyEqual(nbdata.n, nBaroData, 'All barometerData rows written.');
            testCase.verifyEqual(dbv(1).version, '2.19.0', ...
                'dbInfo bumped to 2.19.0 on a corrected v2 export.');
            testCase.verifyTrue(any(strcmp({shorts.shortName}, 'pres002')), ...
                'The pres002 channel row must reach the EPdesktop output.');
            testCase.verifyEqual(nBaroRegions.n, 0, ...
                'No barometer region rows should be written (Ruskin no longer emits them).');
        end

        %% ===== Writers + read-back =====

        function test_rsk2rskfull_structural_parity(testCase)
        % CSV import + derive + derivedepth + RSK2RSKFULL reproduces the
        % Ruskin golden's policy-independent structural tables row-by-row,
        % writes all 2454 barometerData rows with the golden's timestamp
        % range, bumps dbInfo to 3.3.0, and creates the timestamp index.
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, testCase.BAROMETER_CSV);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivedepth(rsk);
            newfile = RSK2RSKFULL(rsk, testCase.MARINE_PRE, ...
                'outputdir', testCase.OutputDir, 'suffix', 'parity');
            outpath = fullfile(testCase.OutputDir, newfile);

            tables = {'schedule', 'scheduleContinuous', 'channelGroup', ...
                      'channelGroupChannel', 'scheduleChannelGroup', ...
                      'channel', 'instrumentChannel'};
            for t = 1:numel(tables)
                RSKsqlite('open', outpath);
                ours = RSKsqlite(['SELECT * FROM ' tables{t} ' ORDER BY 1']);
                RSKsqlite('close');
                RSKsqlite('open', testCase.GOLDEN);
                gold = RSKsqlite(['SELECT * FROM ' tables{t} ' ORDER BY 1']);
                RSKsqlite('close');
                testCase.verifyTrue(isequal(ours, gold), ...
                    sprintf('%s table diverged from the golden.', tables{t}));
            end

            RSKsqlite('open', outpath);
            bd = RSKsqlite(['SELECT COUNT(*) AS n, MIN(timestamp) AS mn, ' ...
                            'MAX(timestamp) AS mx FROM barometerData']);
            dbv = RSKsqlite('SELECT version FROM dbInfo');
            idx = RSKsqlite(['SELECT COUNT(*) AS n FROM sqlite_master WHERE ' ...
                             'type=''index'' AND name=''idx_barometerData_timestamp''']);
            RSKsqlite('close');
            testCase.verifyEqual(bd.n, 2454, 'All 2454 barometerData rows written.');
            testCase.verifyEqual(bd.mn, 1773950520750, ...
                'First barometerData timestamp (true UTC ms) matches the golden.');
            testCase.verifyEqual(bd.mx, 1773951134000, ...
                'Last barometerData timestamp (true UTC ms) matches the golden.');
            testCase.verifyEqual(dbv(1).version, '3.3.0', ...
                'dbInfo bumped to 3.3.0 when a barometer is attached.');
            testCase.verifyEqual(idx.n, 1, 'idx_barometerData_timestamp created.');
        end

        function test_rsk2rskfull_empty_state(testCase)
        % golden -> readdata -> remove -> write scrubs every barometer
        % artefact from the output while preserving the input schema version.
            rsk = openmarine(testCase.GOLDEN);
            rsk = RSKremovebarometer(rsk);
            newfile = RSK2RSKFULL(rsk, testCase.GOLDEN, ...
                'outputdir', testCase.OutputDir, 'suffix', 'empty');
            outpath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outpath);
            nb = RSKsqlite('SELECT COUNT(*) AS n FROM barometer');
            nbd = RSKsqlite('SELECT COUNT(*) AS n FROM barometerData');
            sch = RSKsqlite('SELECT COUNT(*) AS n FROM schedule WHERE label=''sch_patm''');
            cg = RSKsqlite('SELECT COUNT(*) AS n FROM channelGroup WHERE label=''gr_patm''');
            ch = RSKsqlite('SELECT COUNT(*) AS n FROM channel WHERE shortName=''pres002''');
            dbv = RSKsqlite('SELECT version FROM dbInfo');
            RSKsqlite('close');

            testCase.verifyEqual(nb.n, 0, 'No barometer rows after the scrub.');
            testCase.verifyEqual(nbd.n, 0, 'No barometerData rows after the scrub.');
            testCase.verifyEqual(sch.n, 0, 'No sch_patm schedule row.');
            testCase.verifyEqual(cg.n, 0, 'No gr_patm channelGroup row.');
            testCase.verifyEqual(ch.n, 0, 'No pres002 channel row.');
            testCase.verifyEqual(dbv(1).version, '3.3.0', ...
                'Empty-state write preserves the input schema version.');
        end

        function test_golden_readback(testCase)
        % RSKopen on the golden populates barometer/barometerData and the
        % channelGroup family with the Ruskin-written values.
            rsk = RSKopen(testCase.GOLDEN);

            testCase.verifyFalse(isempty(rsk.barometer), ...
                'Golden read-back should populate RSK.barometer.');
            testCase.verifyTrue(isempty(rsk.barometer.serialId), ...
                'The golden was created from the CSV source: empty serialId.');
            testCase.verifyEqual(rsk.barometer.name, 'barometer-partial.csv', ...
                'Golden barometer name is the CSV file name.');
            testCase.verifyEqual(numel(rsk.barometerData.tstamp_ms), 2454, ...
                'Golden carries 2454 barometerData rows.');
            testCase.verifyEqual(rsk.barometerData.tstamp_ms(1), 1773950520750, ...
                'First barometerData timestamp (true UTC ms) matches the golden.');

            testCase.verifyEqual(numel(rsk.channelGroups), 3, ...
                'Golden has gr_Pressure, gr_RBRcoda_chl-a and gr_patm.');
            testCase.verifyTrue(any(strcmp({rsk.channelGroups.label}, 'gr_patm')), ...
                'gr_patm channelGroup loaded.');
            testCase.verifyEqual(numel(rsk.channelGroupChannels), 5, ...
                'Golden has 5 channelGroupChannel linkage rows.');
            testCase.verifyEqual(numel(rsk.scheduleChannelGroups), 3, ...
                'Golden has 3 scheduleChannelGroup linkage rows.');
        end

        %% ===== RSKTOOLS-465 real Ruskin goldens (SL3 / SL4) =====

        function test_sl4_structural_parity(testCase)
        % v3: RSK2RSKFULL output for the SL4 deployment matches Ruskin's
        % corrected golden table-by-table (structural tables + barometerData),
        % bumps dbInfo to 3.3.0, and writes no barometer region rows. The
        % barometer source carries EXCLUSION regions (RSK-14004).
            rsk = openmarine(testCase.SL4_UNC);
            rsk = RSKimportbarometer(rsk, testCase.SL4_SRC);
            rsk = RSKderiveseapressure(rsk);
            rsk = RSKderivedepth(rsk);
            newfile = RSK2RSKFULL(rsk, testCase.SL4_UNC, ...
                'outputdir', testCase.OutputDir, 'suffix', 'sl4parity');
            outpath = fullfile(testCase.OutputDir, newfile);

            tables = {'schedule', 'scheduleContinuous', 'channelGroup', ...
                      'channelGroupChannel', 'scheduleChannelGroup', ...
                      'channel', 'instrumentChannel'};
            for t = 1:numel(tables)
                RSKsqlite('open', outpath);
                ours = RSKsqlite(['SELECT * FROM ' tables{t} ' ORDER BY 1']);
                RSKsqlite('close');
                RSKsqlite('open', testCase.SL4_COR);
                gold = RSKsqlite(['SELECT * FROM ' tables{t} ' ORDER BY 1']);
                RSKsqlite('close');
                testCase.verifyTrue(isequal(ours, gold), ...
                    sprintf('%s diverged from the Ruskin SL4 golden.', tables{t}));
            end

            % barometerData: timestamps exact; pressure to numerical precision
            % (the MATLAB writer stores it slightly less precisely than Ruskin;
            % the in-memory applied patm is exact).
            RSKsqlite('open', outpath);
            ob = RSKsqlite('SELECT timestamp, pressure FROM barometerData ORDER BY timestamp');
            dbv = RSKsqlite('SELECT version FROM dbInfo');
            nbaro = RSKsqlite(['SELECT COUNT(*) AS n FROM region WHERE ' ...
                               'type IN (''CORRECTED'', ''UNCORRECTED'')']);
            RSKsqlite('close');
            RSKsqlite('open', testCase.SL4_COR);
            gb = RSKsqlite('SELECT timestamp, pressure FROM barometerData ORDER BY timestamp');
            RSKsqlite('close');
            testCase.verifyEqual(numel(ob), numel(gb), 'barometerData row count matches golden.');
            testCase.verifyEqual([ob.timestamp]', [gb.timestamp]', 'barometerData timestamps match.');
            testCase.verifyLessThan(max(abs([ob.pressure]' - [gb.pressure]')), 1e-9, ...
                'barometerData pressure matches golden to numerical precision.');
            testCase.verifyEqual(dbv(1).version, '3.3.0', 'dbInfo bumped to 3.3.0.');
            testCase.verifyEqual(nbaro.n, 0, 'No barometer region rows written.');
        end

        function test_sl4_remove_roundtrip(testCase)
        % v3: loading Ruskin's corrected SL4 and removing the barometer reverts
        % the channel/schedule structure and re-derives sea pressure back to the
        % uncorrected values.
            g = RSKopen(testCase.SL4_COR); g = RSKreaddata(g);
            testCase.verifyFalse(isempty(g.barometer), ...
                'Corrected golden read-back populates barometer state.');
            g = RSKremovebarometer(g);
            testCase.verifyTrue(isempty(g.barometer), 'barometer cleared.');
            testCase.verifyFalse(any(strcmp({g.channels.shortName}, 'pres002')), ...
                'pres002 channel removed.');
            testCase.verifyFalse(any(strcmp({g.schedules.label}, 'sch_patm')), ...
                'sch_patm schedule removed.');
            spc = getchannelindex(g, 'Sea Pressure');
            gts = nativems(g.dataArrays{1}.tstamp); gsp = g.dataArrays{1}.values(:, spc);
            u = openmarine(testCase.SL4_UNC);
            uspc = getchannelindex(u, 'Sea Pressure');
            uts = nativems(u.dataArrays{1}.tstamp); usp = u.dataArrays{1}.values(:, uspc);
            [tf, loc] = ismember(gts, uts);
            testCase.verifyGreaterThan(sum(tf), 0, 'Expected overlapping timestamps.');
            testCase.verifyLessThan(max(abs(gsp(tf) - usp(loc(tf)))), 1e-6, ...
                'Sea pressure reverts to the uncorrected values.');
        end

        function test_sl3_forward_applied_patm(testCase)
        % v2: SL3 marine is schema 2.18.2 skinny (Gen3, pressure channel
        % 'pres26'). Applied patm matches Ruskin's golden exactly. The golden is
        % schema 2.19.0 (no reader yet), read via RSKsqlite.
            rsk = openmarine(testCase.SL3_UNC);
            rsk = RSKimportbarometer(rsk, testCase.SL3_SRC);
            rsk = RSKderiveseapressure(rsk);
            obt = round(rsk.barometerData.tstamp_ms); obp = rsk.barometerData.pressure;
            RSKsqlite('open', testCase.SL3_COR);
            g = RSKsqlite('SELECT timestamp, pressure FROM barometerData ORDER BY timestamp');
            RSKsqlite('close');
            gbt = round([g.timestamp]'); gbp = [g.pressure]';
            testCase.verifyEqual(numel(obp), numel(gbp), ...
                'Same barometerData row count as the golden.');
            [tf, loc] = ismember(obt, gbt);
            testCase.verifyTrue(all(tf), 'All applied-patm timestamps present in golden.');
            testCase.verifyEqual(max(abs(obp - gbp(loc))), 0, ...
                'Applied patm matches the Ruskin SL3 golden exactly.');
        end

        function test_marine_2_18_2_epdesktop_accepted(testCase)
        % B2: real Gen3 exports are EPdesktop/skinny, which Ruskin corrects; the
        % marine gate must accept them (RSKTOOLS-465 SL3).
            rsk = openmarine(testCase.V2_FULL_RSK);
            rsk.dbInfo(end).type = 'EPdesktop';
            src = coveringmatrix(rsk, 10.10);
            rsk = RSKimportbarometer(rsk, src);
            testCase.verifyFalse(isempty(rsk.barometer), ...
                'A 2.18.2 EPdesktop marine target must be accepted.');
        end

        function test_sl3_corrected_opens_with_barometer(testCase)
        % B3: MATLAB reads schema 2.19.0 (Ruskin's v2 barometer bump), loading
        % the barometer/barometerData tables.
            rsk = RSKopen(testCase.SL3_COR); rsk = RSKreaddata(rsk);
            testCase.verifyEqual(rsk.dbInfo(end).version, '2.19.0');
            testCase.verifyFalse(isempty(rsk.barometer), ...
                '2.19.0 read-back should populate barometer state.');
            testCase.verifyGreaterThan(numel(rsk.barometerData.pressure), 0, ...
                '2.19.0 read-back should populate barometerData.');
        end

        function test_sl3_rsk2rsk_export_matches_golden(testCase)
        % v2 export parity: correcting the SL3 2.18.2 deployment and writing it
        % with RSK2RSK produces a 2.19.0 EPdesktop file whose barometer/
        % barometerData tables match Ruskin's 2.19.0 golden exactly on patm.
            rsk = openmarine(testCase.SL3_UNC);
            rsk = RSKimportbarometer(rsk, testCase.SL3_SRC);
            rsk = RSKderiveseapressure(rsk);
            newfile = RSK2RSK(rsk, 'outputdir', testCase.OutputDir, 'suffix', 'sl3_v2');
            outpath = fullfile(testCase.OutputDir, newfile);

            RSKsqlite('open', outpath);
            tnames = RSKsqlite('SELECT name FROM sqlite_master WHERE type=''table''');
            dbv = RSKsqlite('SELECT version FROM dbInfo');
            ob = RSKsqlite('SELECT timestamp, pressure FROM barometerData ORDER BY timestamp');
            RSKsqlite('close');
            RSKsqlite('open', testCase.SL3_COR);
            gb = RSKsqlite('SELECT timestamp, pressure FROM barometerData ORDER BY timestamp');
            RSKsqlite('close');

            testCase.verifyTrue(all(ismember({'barometer', 'barometerData'}, {tnames.name})), ...
                'The v2 export must carry the barometer/barometerData tables.');
            testCase.verifyEqual(dbv(1).version, '2.19.0', ...
                'The v2 export must be bumped to 2.19.0.');
            testCase.verifyEqual(numel(ob), numel(gb), ...
                'barometerData row count matches the golden.');
            testCase.verifyEqual([ob.timestamp]', [gb.timestamp]', ...
                'barometerData timestamps match the golden.');
            testCase.verifyLessThanOrEqual(max(abs([ob.pressure]' - [gb.pressure]')), 1e-9, ...
                'barometerData pressure matches the Ruskin SL3 golden.');
        end

        function test_marine_offset_override_removed(testCase)
        % RSKTOOLS-465: the marine offset override was removed -- the marine
        % timebase is read solely from the stored OFFSET_FROM_UTC, so import
        % and derive always resolve the identical offset and the barometerData
        % join round-trips. Passing the old marineTzOffsetHours name must now
        % error (inputParser rejects it), not silently desync the import-time
        % and derive-time offsets.
            rsk = openmarine(testCase.MARINE_PRE);
            src = [0 10.1; 1000 10.1];   % never reached: inputParser errors first
            msg = errormessage(@() RSKimportbarometer(rsk, src, ...
                'marineTzOffsetHours', -4));
            testCase.verifyTrue(contains(msg, 'marineTzOffsetHours'), ...
                'marineTzOffsetHours is removed; passing it must raise.');
        end

        function test_non_finite_source_dropped(testCase)
        % A NaN in a matrix source pressure must be dropped before interp1,
        % not propagated into every neighbouring marine sample's patm.
            rsk = openmarine(testCase.MARINE_PRE);
            cov = coveringmatrix(rsk, 10.0);
            lo = cov(1,1); hi = cov(2,1); mid = round((lo + hi) / 2);
            src = [lo 10.0; mid NaN; hi 10.0];     % interior non-finite pressure
            rsk = RSKimportbarometer(rsk, src);
            rsk = RSKderiveseapressure(rsk);
            Pcol = getchannelindex(rsk, 'Pressure');
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            p = rsk.dataArrays{1}.values(:, Pcol);
            sp = rsk.dataArrays{1}.values(:, SPcol);
            testCase.verifyTrue(all(isfinite(sp)), ...
                'A non-finite source sample must be dropped, not interpolated into NaN.');
            testCase.verifyLessThan(max(abs(sp - (p - 10.0))), 1e-9, ...
                'After dropping the NaN the constant 10.0 dbar source applies everywhere.');
        end

        function test_unsorted_source_matches_sorted(testCase)
        % A time-unsorted matrix source must yield the same correction as the
        % same samples pre-sorted (buildbarometerdata sorts before interp1).
            rsk = openmarine(testCase.MARINE_PRE);
            cov = coveringmatrix(rsk, 0);
            ts = round(linspace(cov(1,1), cov(2,1), 5))';
            p = linspace(9.0, 11.0, 5)';           % varying -> order matters
            ra = RSKderiveseapressure(RSKimportbarometer(rsk, [ts p]));
            rb = RSKderiveseapressure(RSKimportbarometer( ...
                openmarine(testCase.MARINE_PRE), [flipud(ts) flipud(p)]));
            SPcol = getchannelindex(ra, 'Sea Pressure');
            spa = ra.dataArrays{1}.values(:, SPcol);
            spb = rb.dataArrays{1}.values(:, SPcol);
            testCase.verifyTrue(all(isfinite(spa)), 'Sorted-source sea pressure must be finite.');
            testCase.verifyLessThan(max(abs(spa - spb)), 1e-9, ...
                'Reversed-order source must produce identical sea pressure (builder sorts).');
        end

        function test_empty_barometerdata_falls_back_to_constant(testCase)
        % barometer attached but barometerData emptied (partial/hand-edited
        % file): derive must not crash; it falls back to the constant atmosphere.
            rsk = openmarine(testCase.MARINE_PRE);
            rsk = RSKimportbarometer(rsk, coveringmatrix(rsk, 10.0));
            rsk.barometerData = [];                % simulate a partial file
            rsk = RSKderiveseapressure(rsk);       % must not error
            SPcol = getchannelindex(rsk, 'Sea Pressure');
            sp = rsk.dataArrays{1}.values(:, SPcol);
            testCase.verifyTrue(all(isfinite(sp)), ...
                'Empty barometerData must fall back to the constant atmosphere, not NaN/crash.');
        end

    end
end


%% ========================================================================
% Local helpers (tests cannot reach private/ functions; see the classdef
% help for the native-ms and UTC-offset conventions used here).

function rsk = openmarine(path)
    % Open + read a marine fixture.
    rsk = RSKopen(path);
    rsk = RSKreaddata(rsk);
end


function ms = nativems(tstamp)
    % Raw RSK milliseconds (unix ms, the data table's native timebase) from
    % datenum timestamps -- the public equivalent of private/datenum2rsktime.
    ms = round(86400000 * (tstamp(:) - datenum('01-Jan-1970')));
end


function offsetms = marineoffsetms(rsk)
    % Milliseconds to ADD to native timestamps for true UTC, derived from
    % the public parameterKeys OFFSET_FROM_UTC entry (negative = west of
    % UTC, so the correction is -OFFSET_FROM_UTC hours: -4.0 -> +14400000).
    row = find(strcmpi({rsk.parameterKeys.key}, 'OFFSET_FROM_UTC'), 1);
    if isempty(row)
        offsetms = 0;
        return
    end
    offsetms = round(-str2double(rsk.parameterKeys(row).value) * 3600000);
end


function src = coveringmatrix(rsk, value)
    % Constant-pressure Nx2 matrix source [utc_ms dbar] bracketing every
    % schedule of rsk, so all marine samples fall inside the source window.
    allnative = [];
    for i = 1:numel(rsk.dataArrays)
        da = rsk.dataArrays{i};
        if isempty(da)
            continue
        end
        allnative = [allnative; nativems(cat(1, da(:).tstamp))]; %#ok<AGROW>
    end
    offsetms = marineoffsetms(rsk);
    src = [min(allnative) + offsetms, value; ...
           max(allnative) + offsetms, value];
end


function msg = errormessage(fcn)
    % Run fcn expecting an error; return its message ('' when none is
    % thrown, which fails the subsequent contains() verification).
    msg = '';
    try
        fcn();
    catch err
        msg = err.message;
    end
end
