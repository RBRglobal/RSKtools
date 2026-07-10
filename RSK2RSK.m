function newfile = RSK2RSK(RSK, varargin)

% RSK2RSK - Write current rsk structure into a new rsk file.
%
% Syntax: newfile = RSK2RSK(RSK, [OPTIONS])
%
% RSK2RSK writes a new RSK file containing the data and various metadata 
% from the Matlab rsk structure. It is designed to store post-processed 
% data in a sqlite file that is readable by Ruskin. The new rsk file is in 
% "EPdesktop" format, which is the simplest Ruskin table schema. RSK2RSK 
% effectively provides a convenient method for Matlab users to easily share
% post-processed RBR logger data with others without recourse to CSV, MAT,
% or ODV files.
%
% RSK2RSK only supports the v2 schema. A 3.0.0+ RSK (which includes all
% multi-schedule files) raises an error; use RSK2RSKFULL for those, which
% preserves the original schema.
%
% When a barometer is attached (see RSKimportbarometer), its
% barometer/barometerData tables are written into the EPdesktop export and
% the schema is bumped to 2.19.0 so the correction persists in the new file.
%
% Inputs:
%    [Required] - RSK - rsk structure
%
%    [Optional] - outputdir - directory for output rsk file, default is
%                 current directory.
%
%               - suffix - string to append to output rsk file name, 
%                 default is current time in format of YYYYMMDDTHHMM.
%
% Outputs:
%    newfile - file name of output rsk file
%
% Example:
%    rsk = RSKopen('rsk_file.rsk');
%    rsk = RSKreadprofiles(rsk);
%    rsk = RSKaddstationdata(rsk,'profile',1:3,'latitude',[45,44,46],'longitude',[-25,-24,-23]);
%    outputdir = '/Users/Tom/Jerry';
%    newfile = RSK2RSK(rsk,'outputdir',outputdir,'suffix','processed');
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-26

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'outputdir', pwd, @ischar);
addParameter(p, 'suffix', '', @ischar);
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
outputdir = p.Results.outputdir;
suffix = p.Results.suffix;

version = RSK.dbInfo.version;

if str2double(strtok(RSK.dbInfo(end).version, '.')) >= 3
    RSKerror('RSK2RSK only supports the v2 schema; this RSK uses a 3.0.0+ schema (including all multi-schedule files), please use RSK2RSKFULL')
end

newfile = setupOutputFilename(RSK,suffix);
data = convertProfilesIntoTimeseries(RSK);
[data, nchannel] = removeRepeatedTimestamp(data);

if exist([outputdir filesep newfile],'file') == 2
    RSKerror([outputdir filesep newfile ' already exists, please revise suffix for a different name.'])
else
    mksqlite('OPEN',[outputdir filesep newfile]);
    createSchema(nchannel);
    writeData(RSK, data, newfile);
    % v2 barometer persistence: write the barometer/barometerData tables and
    % bump the schema to 2.19.0 (Ruskin's v2 barometer bump) when below it --
    % matching what Ruskin produces for a corrected v2 file. The pres002
    % channel and its applied-patm data column are already written above.
    if isfield(RSK, 'barometer') && ~isempty(RSK.barometer)
        writebarometertables(RSK);
        if ~iscompatibleversion(RSK, 2, 19, 0)
            mksqlite('UPDATE dbInfo SET version = ''2.19.0''');
        end
    end
    mksqlite('CLOSE')
end

fprintf('Wrote: %s/%s\n', outputdir, newfile);

%% Nested functions
function newfile = setupOutputFilename(RSK,suffix)
    [~,name,~] = fileparts(RSK.toolSettings.filename);
    
    if isempty(suffix); 
        suffix = datestr(now,'yyyymmddTHHMM'); 
    end
    
    newfile = [name '_' suffix '.rsk'];
end

function data = convertProfilesIntoTimeseries(RSK)
    d = RSK.dataArrays{1};
    data.tstamp = cat(1,d(:).tstamp);
    data.values = cat(1,d(:).values);
end

function [data, nchannel] = removeRepeatedTimestamp(data)
    [data.tstamp,idx,~] = unique(data.tstamp,'stable');
    data.values = data.values(idx,:);
    nchannel = size(data.values,2);
end

function createSchema(nchannel)
    mksqlite('CREATE TABLE IF NOT EXISTS dbInfo (version VARCHAR(50) PRIMARY KEY, type VARCHAR(50))')
    mksqlite('CREATE TABLE IF NOT EXISTS instruments (instrumentID INTEGER PRIMARY KEY, serialID INTEGER, model TEXT NOT NULL, firmwareVersion TEXT, firmwareType INTEGER, partNumber TEXT  )');
    mksqlite('CREATE TABLE IF NOT EXISTS channels (channelID INTEGER PRIMARY KEY,shortName TEXT NOT NULL,longName TEXT NOT NULL,units TEXT,isMeasured BOOLEAN,isDerived BOOLEAN, label TEXT NOT NULL DEFAULT '''')');
    mksqlite('CREATE TABLE IF NOT EXISTS deployments (deploymentID INTEGER PRIMARY KEY, serialID INTEGER, comment TEXT, loggerStatus TEXT, firmwareVersion TEXT, loggerTimeDrift long, timeOfDownload long, name TEXT, sampleSize INTEGER, hashtag INTEGER)');
    % Mirror Ruskin's EPdesktop layout (and pyRSKtools RSK2RSK): the schedules row
    % holds only mode/gate; period details live in a mode-specific table below, so
    % Ruskin can build the correct Schedule subclass (continuous, burst, ...).
    mksqlite('CREATE TABLE IF NOT EXISTS schedules (scheduleID INTEGER PRIMARY KEY, instrumentID INTEGER, mode TEXT NOT NULL, gate VARCHAR(512))');
    mksqlite('CREATE TABLE IF NOT EXISTS continuous (continuousID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, samplingPeriod long NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS burst (burstID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, samplingPeriod long NOT NULL, repetitionPeriod long NOT NULL, samplingCount INTEGER NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS wave (waveID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, samplingPeriod long NOT NULL, repetitionPeriod long NOT NULL, samplingCount INTEGER NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS tide (tideID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, samplingPeriod long NOT NULL, repetitionPeriod long NOT NULL, samplingCount INTEGER NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS average (averageID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, samplingPeriod long NOT NULL, repetitionPeriod long NOT NULL, samplingCount INTEGER NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS directional (directionalID INTEGER PRIMARY KEY, scheduleID INTEGER NOT NULL, direction VARCHAR(512) NOT NULL, fastPeriod long NOT NULL, slowPeriod long NOT NULL, fastThreshold DOUBLE NOT NULL, slowThreshold DOUBLE NOT NULL)');
    mksqlite('CREATE TABLE IF NOT EXISTS epochs (deploymentID INTEGER PRIMARY KEY, startTime LONG, endTime LONG)');
    mksqlite('CREATE TABLE IF NOT EXISTS region (datasetID INTEGER NOT NULL,regionID INTEGER PRIMARY KEY,type VARCHAR(50),tstamp1 LONG,tstamp2 LONG,label VARCHAR(512),`description` TEXT, `collapsed` BOOLEAN)');
    mksqlite('CREATE TABLE IF NOT EXISTS regionCast (regionID INTEGER,regionProfileID INTEGER,type STRING,FOREIGN KEY(regionID) REFERENCES REGION(regionID) ON DELETE CASCADE )');
    mksqlite('CREATE TABLE IF NOT EXISTS regionProfile (regionID INTEGER,FOREIGN KEY(regionID) REFERENCES REGION(regionID) ON DELETE CASCADE )');
    mksqlite('CREATE TABLE IF NOT EXISTS regionGeoData (regionID INTEGER,latitude DOUBLE,longitude DOUBLE,FOREIGN KEY(regionID) REFERENCES REGION(regionID) ON DELETE CASCADE )');
    mksqlite('CREATE TABLE IF NOT EXISTS regionComment (regionID INTEGER,content VARCHAR(1024),FOREIGN KEY(regionID) REFERENCES REGION(regionID) ON DELETE CASCADE )');
    createTabledata(nchannel);
end

function createTabledata(nchannel)
    tempstr = cell(nchannel,1);
    
    for n = 1:nchannel; 
        tempstr{n} = [', channel', sprintf('%02d',n), ' DOUBLE'];
    end
    
    mksqlite(['CREATE TABLE IF NOT EXISTS data (tstamp BIGINT PRIMARY KEY ASC' tempstr{:} ')']);
end

function writeData(RSK,data,newfile)    
    
    % Note that 'feature' is an undocumented MATLAB function 
    currentEncoding = feature('DefaultCharacterSet');
    if ~strcmpi(currentEncoding,'UTF-8')
        feature('DefaultCharacterSet','UTF-8');
    end

    insertDbInfo(RSK)
    insertInstruments(RSK)
    insertDeployments(RSK,data,newfile)
    insertSchedules(RSK)
    insertEpochs(RSK,data)
    insertChannels(RSK)
    insertData(data)
    insertRegionTables(RSK)  
        
    feature('DefaultCharacterSet',currentEncoding);

end

function insertDbInfo(RSK)
    % RSK2RSK only writes v2 files (3.0.0+ is rejected above) in the EPdesktop data
    % layout, so write the source version (the caller bumps it to 2.19.0 for a
    % corrected v2 export) and force the EPdesktop type.
    formatAndTransact('INSERT INTO dbInfo VALUES','("%s","EPdesktop")',{RSK.dbInfo(end).version});
end

function insertInstruments(RSK)
    formatAndTransact('INSERT INTO instruments VALUES','(%i,%i,"%s","%s",%i,"%s")',{RSK.instruments.instrumentID,RSK.instruments.serialID, RSK.instruments.model,RSK.instruments.firmwareVersion,RSK.instruments.firmwareType,RSK.instruments.partNumber});
end

function insertDeployments(RSK,data,newfile)
    formatAndTransact('INSERT INTO deployments (deploymentID,serialID,firmwareVersion,timeOfDownload,name,sampleSize) VALUES','(%i,%i,"%s",%f,"%s",%i)',{RSK.deployments.deploymentID, RSK.instruments.serialID, readfirmwarever(RSK), RSK.deployments.timeOfDownload, newfile, length(data.values)});
end

function insertSchedules(RSK)
    for i = 1:RSK.scheduleNumber
        sched = RSK.schedules(i);
        if isfield(sched, 'instrumentID') && ~isempty(sched.instrumentID)
            instrumentID = sched.instrumentID;
        else
            instrumentID = RSK.instruments.instrumentID;
        end
        gate = '';
        if isfield(sched, 'gate') && ~isempty(sched.gate)
            gate = sched.gate;
        end
        formatAndTransact('INSERT INTO schedules (scheduleID,instrumentID,mode,gate) VALUES', ...
            '(%i,%i,"%s","%s")', {sched.scheduleID, instrumentID, sched.mode, gate});

        % Write the mode-specific table so Ruskin can build the right Schedule
        % subclass (an empty mode table makes it throw a cast exception).
        mode = lower(sched.mode);
        if strcmpi(mode, 'ddsampling') && isfield(RSK, 'directional')
            d = RSK.directional;
            formatAndTransact(['INSERT INTO directional (directionalID,scheduleID,direction,' ...
                'fastPeriod,slowPeriod,fastThreshold,slowThreshold) VALUES'], '(%i,%i,"%s",%i,%i,%f,%f)', ...
                {d.directionalID, sched.scheduleID, d.direction, d.fastPeriod, d.slowPeriod, ...
                 d.fastThreshold, d.slowThreshold});
        elseif any(strcmpi(mode, {'burst','wave','tide','average'})) && isfield(RSK, mode)
            m = RSK.(mode);
            idcol = [mode 'ID'];
            formatAndTransact(['INSERT INTO ' mode ' (' idcol ',scheduleID,samplingPeriod,' ...
                'repetitionPeriod,samplingCount) VALUES'], '(%i,%i,%i,%i,%i)', ...
                {m.(idcol), sched.scheduleID, m.samplingPeriod, m.repetitionPeriod, m.samplingCount});
        else
            % continuous (the default single-period mode)
            if isfield(RSK, 'continuous') && isfield(RSK.continuous, 'samplingPeriod')
                contID = RSK.continuous.continuousID;
                sp = RSK.continuous.samplingPeriod;
            else
                contID = i;
                sp = 1000 * readsamplingperiod(RSK, i);
            end
            formatAndTransact('INSERT INTO continuous (continuousID,scheduleID,samplingPeriod) VALUES', ...
                '(%i,%i,%i)', {contID, sched.scheduleID, sp});
        end
    end
end

function insertEpochs(RSK,data) 
    formatAndTransact('INSERT INTO epochs VALUES','(%i,%f,%f)',num2cell([RSK.epochs.deploymentID, round(datenum2rsktime(data.tstamp(1))), round(datenum2rsktime(data.tstamp(end)))]));
end

function insertChannels(RSK)
    % Write `label` (= longName) too: Ruskin displays the label, falling back to a
    % shortName->name lookup when it is empty. A derived channel that inherits its
    % source's shortName (e.g. Temperature Corrected -> temp21) would otherwise show
    % under the source channel's name. (pyRSKtools RSK2RSK sets label the same way.)
    formatAndTransact('INSERT INTO channels (channelID,shortName,longName,units,isMeasured,isDerived,label) VALUES','(%i,"%s","%s","%s",1,0,"%s")',{RSK.channels.channelID;RSK.channels.shortName;RSK.channels.longName;RSK.channels.units;RSK.channels.longName});
end

function insertData(data)
    N = 5000;
    batch = 1:ceil(length(data.tstamp)/N);
    for k = batch
        ind = 1+N*(k-1) : min(N*k, length(data.tstamp));      
        formatAndTransact('INSERT INTO data VALUES',strcat('(%i',repmat(', %f',1,size(data.values(ind,:),2)), ')'), num2cell([round(datenum2rsktime(data.tstamp(ind,1))), data.values(ind,:)])');
    end           
end

function insertRegionTables(RSK)
    if isfield(RSK,'region')   
        insertRegion(RSK)
        insertRegionProfile(RSK)
        
        if isfield(RSK,'regionCast'); 
            insertRegionCast(RSK); 
        end
        
        if isfield(RSK,'regionGeoData'); 
            insertRegionGeoData(RSK); 
        end
        
        if isfield(RSK,'regionComment'); 
            insertRegionComment(RSK); 
        end       
    end  
end

function insertRegion(RSK)
    if isfield(RSK.region,'description');
        if isfield(RSK.region,'collapsed');
            formatAndTransact('INSERT INTO region (datasetID,regionID,type,tstamp1,tstamp2,label,description,collapsed) VALUES','(%i,%i,"%s",%i,%i,"%s","%s",%i)',struct2cell(RSK.region));
        else   
        formatAndTransact('INSERT INTO region (datasetID,regionID,type,tstamp1,tstamp2,label,description) VALUES','(%i,%i,"%s",%i,%i,"%s","%s")',struct2cell(RSK.region));   
        end    
    else
        if isfield(RSK.region,'collapsed');
            formatAndTransact('INSERT INTO region (datasetID,regionID,type,tstamp1,tstamp2,label,collapsed) VALUES','(%i,%i,"%s",%i,%i,"%s",%i)',struct2cell(RSK.region));
        else 
        formatAndTransact('INSERT INTO region (datasetID,regionID,type,tstamp1,tstamp2,label) VALUES','(%i,%i,"%s",%i,%i,"%s")',struct2cell(RSK.region));       
        end
    end
end

function insertRegionCast(RSK)
    formatAndTransact('INSERT INTO regionCast VALUES','(%i,%i,"%s")',struct2cell(RSK.regionCast));
end

function insertRegionProfile(RSK)
    formatAndTransact('INSERT INTO regionProfile VALUES','(%i)',num2cell(find(strcmp({RSK.region.type},'PROFILE'))));     
end

function insertRegionGeoData(RSK)
    formatAndTransact('INSERT INTO regionGeoData VALUES','(%i,%f,%f)',struct2cell(RSK.regionGeoData));
end  

function insertRegionComment(RSK)
    formatAndTransact('INSERT INTO regionComment VALUES','(%i,"NULL")',num2cell([RSK.regionComment.regionID]));   
end 

function sql = buildSQLstring(values, sql_fmt)
    temp1 = reshape(values, numel(values), 1);
    temp2 = sprintf([sql_fmt ',\n'],temp1{:});
    sql = temp2(1:length(temp2)-2);
end

function doTransaction(SQL)
    mksqlite('begin')
    mksqlite(SQL)
    mksqlite('commit')
end

function formatAndTransact(insertString, sql_fmt, values)
    sql = buildSQLstring(values, sql_fmt);

    if strncmp(insertString,'INSERT INTO data',16)
        sql = strrep(sql, 'NaN', 'null');    
    end

    doTransaction([insertString sql]);
end

end