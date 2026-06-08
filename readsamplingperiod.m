function [samplingperiod, samplingperiodSlow] = readsamplingperiod(RSK, scheduleNumber)

% readsamplingperiod - Returns the sampling period information.
%
% Syntax1:  samplingperiod = readsamplingperiod(RSK)
%
% To return the sampling period of continuous mode or fast sampling period
% of DD (directional dependent) mode
%
% Syntax2: [samplingperiod, samplingperiodSlow] = readsamplingperiod(RSK)
%
% To return the fast and slow sampling period of DD mode
% 
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata.
%
%    [Optional] - scheduleNumber - the index of the schedule to be read, default the first schedule
%
% Outputs:
%    samplingperiod - In seconds.
%
%    samplingperiodSlow [optional] - In seconds.
%
% See also: readfirmwarever, returnversion.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-05-26

% Set default value for scheduleNumber if not provided
if nargin < 2
    scheduleNumber = 1;
end

mode = lower(RSK.schedules(scheduleNumber).mode);

if strcmpi(mode, 'ddsampling')
    samplingperiod = RSK.directional.fastPeriod/1000;
    if nargout == 2
        samplingperiodSlow = RSK.directional.slowPeriod/1000;
    end
elseif strcmpi(mode, 'fetching')
    RSKerror('"Fetching" files do not have a sampling period');
else
    try
        % Find the index where scheduleId matches scheduleNumber
        try
            idx = find([RSK.(mode).scheduleId] == scheduleNumber, 1);
        catch
            idx = find([RSK.(mode).scheduleID] == scheduleNumber, 1); % field name is different for old schemas
        end
        % Check if a match was found
        if ~isempty(idx)
            % Access the corresponding samplingPeriod and convert to seconds
            samplingperiod = RSK.(mode)(idx).samplingPeriod / 1000;
        else
            error('No matching scheduleId found for scheduleNumber = %d', scheduleNumber);
        end
    catch
        samplingperiod = RSK.schedules.samplingPeriod/1000;
    end
    if nargout == 2
        RSKerror('Only DD mode supports two sampling rates, please specify one output only.')
    end
end

end