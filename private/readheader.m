function RSK = readheader(RSK)

% readheader - Read non-standard tables that are populated in rsk files.
%
% Syntax:  [RSK] = readheader(RSK)
%
% Opens the non-standard populated tables of rsk files, including the
% appSettings, parameters, parameterKeys, geodata, downsample, ranging and
% instrumentSensors, if exists.
%
% Inputs:
%    RSK - Structure of rskopened using RSKopen.m.
%
% Outputs:
%    RSK - Structure containing logger metadata and downsample, if exists.
%
% See also: RSKopen.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2024-10-31

version = RSK.dbInfo.version;

if str2double(version(1)) >= 3
    appSetting_query = ['SELECT datasetId as deploymentID,'...
                        'ruskinVersion '...
                        'FROM appSetting'];
    ranging_query = ['SELECT ic.instrumentId as instrumentID,'...
                            'ic.channelId as channelID,'...
                            'ic.channelOrder,'...
                            'ic.mode,'...
                            'ic.gain,'...
                            'c.availableGains '...
                            'FROM instrumentchannel ic '...
                            'JOIN channel c ON ic.channelId = c.id '];
    instrumentSensor_query = ['SELECT id as deploymentID,'...
                                'instrumentId as instrumentID,'...
                                'sensorId as sensorID,'...
                                'channelOrder,'...
                                'serialId as serialID,'...
                                'detail '...
                                'FROM instrumentSensor'];

else
    appSetting_query = 'select * from appSettings';
    ranging_query = 'select * from ranging';
    instrumentSensor_query = 'select * from instrumentSensors';
end

tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');

if any(strcmpi({tables.name}, 'schedules')) | any(strcmpi({tables.name}, 'schedule'))
    RSK = readsamplingdetails(RSK);
end

if any(strcmpi({tables.name}, 'parameters')) | any(strcmpi({tables.name}, 'parameter') | any(strcmpi({tables.name}, 'setting')))
    RSK = readparameters(RSK);
end

if any(strcmpi({tables.name}, 'geodata'))
    RSK = readgeodata(RSK);
end

if any(strcmpi({tables.name}, 'appSettings')) | any(strcmpi({tables.name}, 'appSetting'))
    
    RSK.appSettings = doSelect(RSK, appSetting_query);  
end

if any(strcmpi({tables.name}, 'downsample_caches')) | any(strcmpi({tables.name}, 'downsampleCache'))
    RSK = readdownsample(RSK);
end

if any(strcmpi({tables.name}, 'ranging')) | any(strcmpi({tables.name}, 'instrumentChannel'))
    RSK.ranging = doSelect(RSK, ranging_query);
end

if any(strcmpi({tables.name}, 'instrumentSensors')) | any(strcmpi({tables.name}, 'instrumentSensor'))
    RSK.instrumentSensors = doSelect(RSK, instrumentSensor_query); 
end

end

