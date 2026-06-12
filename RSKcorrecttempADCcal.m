function RSK = RSKcorrecttempADCcal(RSK, varargin)
% RSKcorrecttempADCcal - Add a Temperature Corrected channel with periodic A2D self-calibration outliers removed.
%
% Syntax:  RSK = RSKcorrecttempADCcal(RSK, [OPTIONS])
%
% Reads the temperature channel and the sample timestamps from RSK, calls the
% routines.correcttempADCcal routine to remove the once-per-minute
% A2D self-calibration outliers, and adds the cleaned series as a new 'Temperature
% Corrected' channel. The original channel is left unchanged. The numerical work
% lives in the standalone routine; this function is the RSK-aware wrapper that
% pulls the arrays out per cast, calls the routine, and writes the result back.
%
% If the periodic self-calibration signature cannot be confirmed (the instrument
% does not perform it, or the record is too short to verify), the function makes
% no change, so the 'Temperature Corrected' channel is added identical to the
% source (no error, no warning).
%
% Inputs:
%    [Required] - RSK - Structure containing logger data.
%
%    [Optional] - channel - Longname of the temperature channel to clean.
%                           Default is 'Temperature'.
%
%                 schedule - Schedule to work on. Can be a schedule name
%                       (string) or
%                       'default'. Here 'default' is the reserved generic
%                       default selector, not a literal label: it resolves
%                       to the schedule with the most non-NaN Conductivity
%                       samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Structure with an added 'Temperature Corrected' channel.
%
% Example:
%    rsk = RSKopen('deployment.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKcorrecttempADCcal(rsk);
%
%    % Or batch a folder of files:
%    if ~isfolder('corrected'); mkdir('corrected'); end
%    files = dir(fullfile('deployment', '*.rsk'));
%    for k = 1:numel(files)
%        rsk = RSKopen(fullfile('deployment', files(k).name));
%        rsk = RSKreaddata(rsk);
%        rsk = RSKcorrecttempADCcal(rsk);   % adds Temperature Corrected
%        RSK2RSK(rsk, 'outputdir', 'corrected');           % writes the corrected copy
%    end
%
% See also: routines.correcttempADCcal.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-04

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'channel', 'Temperature', @ischar);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:});

RSK = p.Results.RSK;
channel = p.Results.channel;
schedule = p.Results.schedule;

checkDataField(RSK)
scheduleId = resolveschedule(RSK, schedule);

Tcol = getchannelindex(RSK, channel);
srcUnit = RSK.channels(Tcol).units;
srcShortName = RSK.channels(Tcol).shortName;

% Inherit the source temperature channel's type (shortName) and units, so the new
% channel reads as a temperature channel rather than the generic 'cnt_00' count.
RSK = addchannelmetadata(RSK, 'shortName', srcShortName, 'longName', 'Temperature Corrected', ...
    'units', srcUnit, 'unitsPlainText', srcUnit);
Ccol = getchannelindex(RSK, 'Temperature Corrected');

data = RSK.dataArrays{scheduleId};
castidx = getdataindex(RSK, 'scheduleId', scheduleId);

nReplaced = 0;
for ndx = castidx
    temperature = data(ndx).values(:, Tcol);
    % The routine takes time in seconds. Recover the instrument's integer
    % milliseconds first (a plain datenum subtraction loses ~14 us to
    % large-magnitude cancellation and can flip a near-tie grid slot on
    % high-rate data), then express elapsed seconds.
    ms = round((data(ndx).tstamp - 719529) * 86400000);
    time = (ms - ms(1)) / 1000;
    [corrected, mask] = ...
        routines.correcttempADCcal(temperature, time);
    RSK.dataArrays{scheduleId}(ndx).values(:, Ccol) = corrected;
    nReplaced = nReplaced + sum(mask);
end

logentry = sprintf(['Schedule %s Temperature Corrected added: removed periodic A2D ' ...
    'self-calibration outliers from %s (%d samples) via correcttempADCcal.'], ...
    num2str(scheduleId), channel, nReplaced);
RSK = RSKappendtolog(RSK, logentry);

% Pad the new channel with NaN in every other schedule for structural consistency.
RSK = appendnanchannel(RSK, scheduleId, Ccol);

% Sync RSK.data snapshot at public-function exit.
RSK.data = RSK.dataArrays{1};

end
