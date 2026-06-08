function RSK = readparameters(RSK)

%READPARAMETERS - Read the current parameters.
%
% Syntax:  [RSK] = READPARAMETERS(RSK)
%
% Reads the table that contains parameter information and adds it to the
% RSK structure. If there are many sets of parameters, it will select the
% most recent/current values. 
%
% Inputs:
%    RSK - Structure containing some logger metadata.
%
% Outputs:
%    RSK - Structure containing previously present logger metadata as well
%          as parameters.
%
% See also: readheaderfull.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-30

version = RSK.dbInfo.version;

if str2double(version(1)) >= 3
    parameter_query =  ['SELECT s.id as parameterID,'...
                        'c.timestamp as tstamp '...
                        'FROM setting s '...
                        'JOIN calibrationPropertyTimestamp c ON s.id = c.id '...
                        'ORDER by s.id ASC'];

    parameterKey_query = ['SELECT settingLogId as parameterID,'...
                            'key,'...
                            'value '...
                            'FROM setting'];
else
    parameter_query = 'select * from parameters';
    parameterKey_query = 'select * from parameterKeys';
end

RSK.parameters = doSelect(RSK, parameter_query);

tables = doSelect(RSK, 'SELECT name FROM sqlite_master WHERE type="table"');

if iscompatibleversion(RSK, 1, 13, 4) && (any(strcmpi({tables.name}, 'parameterKeys')) | any(strcmpi({tables.name}, 'parameterKey')) | any(strcmpi({tables.name}, 'setting')))
    RSK.parameterKeys = doSelect(RSK, parameterKey_query); 
    if length(RSK.parameters) > 1
        [~, currentidx] = max([RSK.parameters.tstamp]);
        currentparamId = RSK.parameters(currentidx).parameterID;
        currentvalues = ([RSK.parameterKeys.parameterID] == currentparamId);
        RSK.parameterKeys = RSK.parameterKeys(currentvalues);
    end
else
    [~, currentidx] = max([RSK.parameters.tstamp]);
    RSK.parameters = RSK.parameters(currentidx);
end

end