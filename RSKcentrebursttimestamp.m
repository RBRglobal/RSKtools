function RSK = RSKcentrebursttimestamp(RSK)

% RSKcentrebursttimestamp - Modify wave/BPR file time stamp in data field
% from beginning to middle of the burst.
%
% Syntax:  [RSK] = RSKcentrebursttimestamp(RSK)
% 
% For wave or BPR loggers, Ruskin stores the raw high frequency values in 
% the burstData field. The data field is composed of one sample for each 
% burst with time stamp set to be the first value of each burst period; 
% the sample is the average of the values during the corresponding burst.
% For users' convenience, this function modifies the time stamp from 
% beginning of each burst to be the middle of it.
% 
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata and data.
%
% Outputs:
%    RSK - Structure containing the logger metadata, and data with 
%          corrected time stamp.
%
% Example: 
%    rsk = RSKcentrebursttimestamp(rsk);
%
% See also: RSKreaddata, RSKreadburstdata.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-31


p = inputParser;
addRequired(p, 'RSK', @isstruct);
parse(p, RSK)

RSK = p.Results.RSK;


checkDataField(RSK)

if ~isfield(RSK,'burstData')
    RSK = RSKreadburstdata(RSK);
    if ~isfield(RSK,'burstData')
        return
    else
        RSK = rmfield(RSK,'burstData');
    end
end

    % Auto-detect BURST schedules
    burstSchedules = [];
    if isfield(RSK.schedules, 'mode')
        for i = 1:length(RSK.schedules)
            if strcmpi(RSK.schedules(i).mode, 'BURST')
                burstSchedules = [burstSchedules, i];
            end
        end
    end

    % Fallback to schedule 1 for old schema files
    if isempty(burstSchedules)
        burstSchedules = 1;
    end

    for s = burstSchedules
        dataset = RSK.dataArrays{s};

        if isfield(RSK.schedules,'samplingCount')
            dt = (RSK.schedules(s).samplingCount/2)*readsamplingperiod(RSK, s)/86400;
        elseif isfield(RSK,'wave') && isfield(RSK.wave,'samplingCount')
            dt = (RSK.wave.samplingCount/2)*readsamplingperiod(RSK, s)/86400;
        else
            RSKwarning('samplingCount cannot be found%s', scheduletag(RSK, s));
            continue
        end

        for ndx = 1:length(dataset)
            dataset(ndx).tstamp = dataset(ndx).tstamp + dt;
        end

        RSK.dataArrays{s} = dataset;
    end

    % Option D: sync at function exit
    RSK.data = RSK.dataArrays{1};

end
