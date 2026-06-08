% test_rsk2rskfull_export - Generate two RSK files for manual Ruskin verification.
%
% Exports a v3.0.0 multi-schedule and a v3.2.0 single-schedule RSK using
% RSK2RSKFULL, with a derived channel added to exercise all fixes:
%   Fix 1: NULL safety (derived channel fields)
%   Fix 2: Preserve original DB longName
%   Fix 3: instrumentChannel rows for derived channels
%   Fix 4: Downsample cache cleanup
%   Fix 5: Schema-aware data table (DOUBLE vs REAL, no FK for v3.2.0)
%   Fix 6: Globally unique row IDs (v3.0.0 multi-schedule)
%
% Usage:
%   cd /path/to/rsktools
%   test_rsk2rskfull_export
%
% Output files are written to a 'rsk2rskfull_test_output' folder on the
% Desktop. Open them in Ruskin to verify they load without errors.

%% Setup
outputDir = fullfile(getenv('HOME'), 'Desktop', 'rsk2rskfull_test_output');
if ~isfolder(outputDir)
    mkdir(outputDir);
end

fixtureDir = fullfile(fileparts(mfilename('fullpath')), 'tests', 'rsks', 'rsktools', 'v300');

fprintf('\n=== RSK2RSKFULL Export Test ===\n');
fprintf('Output directory: %s\n\n', outputDir);

%% v3.0.0 multi-schedule (2 schedules: s.CTD + s.ODO)
fprintf('--- v3.0.0 multi-schedule ---\n');
inputpath_v300 = fullfile(fixtureDir, 'ful_cont_3.0.0_profiling.rsk');
rsk300 = RSKopen(inputpath_v300);
rsk300 = RSKreaddata(rsk300);
fprintf('  Opened: %d schedules, %d channels\n', rsk300.scheduleNumber, length(rsk300.channels));

% Add a derived channel to schedule 1 to exercise Fixes 1, 3
nsamples = size(rsk300.dataArrays{1}(1).tstamp, 1);
newdata(1).values = rand(nsamples, 1) * 2;  % fake velocity data
rsk300 = RSKaddchannel(rsk300, 'data', newdata, 'channel', 'Velocity', 'unit', 'm/s', 'schedule', 1);
fprintf('  Added derived channel: Velocity (schedule 1)\n');
fprintf('  Total channels now: %d\n', length(rsk300.channels));

% Force per-schedule IDs starting from 1 to exercise Fix 6
for s = 1:rsk300.scheduleNumber
    n = size(rsk300.dataArrays{s}(1).id, 1);
    rsk300.dataArrays{s}(1).id = (1:n)';
end
fprintf('  Forced per-schedule IDs to start from 1 (tests Fix 6: global IDs)\n');

newfile_v300 = RSK2RSKFULL(rsk300, inputpath_v300, 'outputdir', outputDir, 'suffix', 'v300_test');
fprintf('  Exported: %s\n', newfile_v300);

% Verify key properties of the output
outpath_v300 = fullfile(outputDir, newfile_v300);
mksqlite('open', outpath_v300);

fprintf('\n  Verification:\n');

% Fix 2: Check longName preservation
origChan = mksqlite('SELECT longName FROM channel WHERE shortName=''doxy36''');
if ~isempty(origChan)
    fprintf('    Fix 2 (dbLongName): doxy36 longName = "%s"', origChan.longName);
    if contains(origChan.longName, char(8322)) % Unicode subscript 2
        fprintf(' [OK - Unicode preserved]\n');
    else
        fprintf(' [WARN - Unicode may be lost]\n');
    end
end

% Fix 1: Check NULL safety on derived channel
velChan = mksqlite('SELECT unitPlainText, availableGains, isMeasured, isDerived FROM channel WHERE shortName=''pvel00''');
if ~isempty(velChan)
    nullFields = {};
    if ~ischar(velChan.unitPlainText) || isempty(velChan.unitPlainText); nullFields{end+1} = 'unitPlainText'; end
    if ~ischar(velChan.availableGains); nullFields{end+1} = 'availableGains'; end  % empty string is OK
    if isempty(velChan.isMeasured); nullFields{end+1} = 'isMeasured'; end
    if isempty(velChan.isDerived); nullFields{end+1} = 'isDerived'; end
    if isempty(nullFields)
        fprintf('    Fix 1 (NULL safety): All fields non-NULL [OK]\n');
    else
        fprintf('    Fix 1 (NULL safety): NULL fields: %s [FAIL]\n', strjoin(nullFields, ', '));
    end
end

% Fix 3: Check instrumentChannel row for Velocity
velIC = mksqlite('SELECT channelId, moduleId, channelStatus FROM instrumentChannel WHERE channelId IN (SELECT id FROM channel WHERE shortName=''pvel00'')');
if ~isempty(velIC)
    fprintf('    Fix 3 (instrumentChannel): Row exists, moduleId=%d, status=%d [OK]\n', velIC.moduleId, velIC.channelStatus);
else
    fprintf('    Fix 3 (instrumentChannel): No row found [FAIL]\n');
end

% Fix 6: Check global row IDs
ids = mksqlite('SELECT MIN(id) as minId, MAX(id) as maxId, COUNT(*) as cnt FROM data');
uniqueIds = mksqlite('SELECT COUNT(DISTINCT id) as cnt FROM data');
if ids.cnt == uniqueIds.cnt && ids.minId == 1 && ids.maxId == ids.cnt
    fprintf('    Fix 6 (global IDs): %d rows, IDs 1..%d, all unique [OK]\n', ids.cnt, ids.maxId);
else
    fprintf('    Fix 6 (global IDs): %d rows, %d unique, range %d..%d [FAIL]\n', ids.cnt, uniqueIds.cnt, ids.minId, ids.maxId);
end

mksqlite('close');

%% v3.2.0 single-schedule (CCAL)
fprintf('\n--- v3.2.0 single-schedule ---\n');
inputpath_v320 = fullfile(fixtureDir, 'ful_cont_3.2.0_CPtest.rsk');
rsk320 = RSKopen(inputpath_v320);
rsk320 = RSKreaddata(rsk320);
fprintf('  Opened: %d schedule, %d channels\n', rsk320.scheduleNumber, length(rsk320.channels));

newfile_v320 = RSK2RSKFULL(rsk320, inputpath_v320, 'outputdir', outputDir, 'suffix', 'v320_test');
fprintf('  Exported: %s\n', newfile_v320);

% Verify key properties of the output
outpath_v320 = fullfile(outputDir, newfile_v320);
mksqlite('open', outpath_v320);

fprintf('\n  Verification:\n');

% Fix 4: Check downsample cleanup
ds = mksqlite('SELECT name FROM sqlite_master WHERE type=''table'' AND name LIKE ''dataDownsample%''');
caches = mksqlite('SELECT COUNT(*) as cnt FROM downsample_caches');
if isempty(ds) && caches.cnt == 0
    fprintf('    Fix 4 (downsample): No dataDownsample tables, caches empty [OK]\n');
else
    nTables = 0; if ~isempty(ds); nTables = length(ds); end
    fprintf('    Fix 4 (downsample): %d dataDownsample tables, %d cache rows [FAIL]\n', nTables, caches.cnt);
end

% Fix 5: Check data table schema
schema = mksqlite('SELECT sql FROM sqlite_master WHERE type=''table'' AND name=''data''');
hasDouble = contains(schema.sql, 'DOUBLE');
hasWithoutRowid = contains(schema.sql, 'WITHOUT ROWID');
hasConstraint = contains(schema.sql, 'CONSTRAINT');
fkIdx = mksqlite('SELECT name FROM sqlite_master WHERE type=''index'' AND tbl_name=''data'' AND name LIKE ''FK_%''');
if hasDouble && hasWithoutRowid && ~hasConstraint && isempty(fkIdx)
    fprintf('    Fix 5 (data schema): DOUBLE columns, WITHOUT ROWID, no FK [OK]\n');
else
    issues = {};
    if ~hasDouble; issues{end+1} = 'missing DOUBLE'; end
    if ~hasWithoutRowid; issues{end+1} = 'missing WITHOUT ROWID'; end
    if hasConstraint; issues{end+1} = 'has CONSTRAINT'; end
    if ~isempty(fkIdx); issues{end+1} = 'has FK index'; end
    fprintf('    Fix 5 (data schema): %s [FAIL]\n', strjoin(issues, ', '));
end

mksqlite('close');

%% Summary
fprintf('\n=== Output Files ===\n');
fprintf('  v3.0.0: %s\n', outpath_v300);
fprintf('  v3.2.0: %s\n', outpath_v320);
fprintf('\nOpen these in Ruskin to verify they load correctly.\n');
fprintf('Check that all channels are visible, data plots correctly, and no errors appear.\n\n');
