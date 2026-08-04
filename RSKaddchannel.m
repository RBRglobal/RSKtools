function [RSK] = RSKaddchannel(RSK, varargin)

% RSKaddchannel - Add a new channel with defined channel name and
% unit. If the new channel already exists in the RSK structure, it
% will overwrite the old one.
%
% Syntax:  [RSK] = RSKaddchannel(RSK,'data',data,[OPTIONS])
% 
% Inputs: 
%    [Required] - RSK - Structure containing the logger metadata and data. 
%    
%                 data - Structure containing the data to be added. The 
%                        data for the new channel must be stored in a field
%                        called "values" (i.e., data.values).  If the data 
%                        is arranged as profiles in the RSK structure, then
%                        data must be a 1xN array of structures of where 
%                        N = length(RSK.data).
% 
%    [Optional] - channel - name of the added channel, default is 'unknown'
%
%                 unit - unit of the added channel, default is 'unknown'
%
%                 unitPlainText - unit of the added channel in plain text, default is 'unknown'
%
%                 schedule - schedule to work on. Default is 'default',
%                 which is the reserved generic default selector (not a
%                 literal schedule label): it resolves to the schedule
%                 with the most non-NaN Conductivity samples, then
%                 Temperature, then schedule 1. Can also be a label
%                 string. This function requires an
%                 explicit schedule on multi-schedule files.
%
% Outputs:
%    RSK - Updated structure containing the new channel.
%
% Example:
%    rsk = RSKopen('file.rsk');
%    rsk = RSKreaddata(rsk);
%
%    % Add a Practical Salinity channel from externally computed values.
%    % The unit may be left as an empty string ('') when it is unknown.
%    data.values = salinity;
%    rsk = RSKaddchannel(rsk, 'data', data, 'channel', 'Practical Salinity', 'unit', '');
%
% See also: RSKcreate, RSKderivesalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'data', [], @isstruct);
addParameter(p, 'channel', 'unknown', @ischar);
addParameter(p, 'unit', 'unknown', @ischar);
addParameter(p, 'unitPlainText', 'unknown', @ischar);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
data = p.Results.data;
channel = p.Results.channel;
unit = p.Results.unit;
unitPlainText = p.Results.unitPlainText;
schedule = p.Results.schedule;

if RSK.scheduleNumber > 1 && ischar(schedule) && strcmpi(schedule, 'default')
    RSKerror('Specify ''schedule'' when adding a channel to a multi-schedule RSK.');
end
scheduleId = resolveschedule(RSK, schedule);

temp = RSK.dataArrays{scheduleId};


if isempty(data)
    RSKwarning('Please specify data to add.')
    return
end

shortName = getchannelshortname(channel);
RSK = addchannelmetadata(RSK, 'shortName',shortName{:},'longName', channel,'units', unit); 
Ncol = getchannelindex(RSK, channel);
castidx = getdataindex(RSK,'scheduleId', scheduleId);
    
for ndx = castidx
   if ~isequal(size(data(ndx).values), size(temp(ndx).tstamp));
       RSKerror('The dimensions of the new channel data structure must be consistent with data structure in the selected schedule.')
   else
       temp(ndx).values(:,Ncol) = data(ndx).values(:);
   end
end

RSK.dataArrays{scheduleId} = temp;
RSK = appendnanchannel(RSK, scheduleId, Ncol);
RSK.data = RSK.dataArrays{1};
if isempty(unit)
    unitText = '';
else
    unitText = [' (' unit ')'];
end
logentry = [channel unitText ' added to the data table by RSKaddchannel' scheduletag(RSK, scheduleId) '.'];
RSK = RSKappendtolog(RSK, logentry);

end
