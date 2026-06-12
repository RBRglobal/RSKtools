function RSK = RSKtimeseries2profiles(RSK, varargin)

% RSKtimeseries2profiles - Detect profiles in existing time series data in
% RSK structure (RSK.data) and organise it into profiles.
%
% Syntax:  [RSK] = RSKtimeseries2profiles(RSK, [OPTIONS])
% 
% Call RSKfindprofiles to detect up and down casts using the same algorithm
% that logger/Ruskin uses. Reorganise the time series data based on the
% redetected profile information. Must be used for time series data only.
%
% Note: By contrast, RSKreadprofiles directly read profile data from the
% RSK file (i.e. from disk), while RSKtimeseries2profiles convert current 
% RSK structure time series data (i.e. from memory) into profiles.
%
% Inputs: 
%    [Required] - RSK - Structure containing the logger time series data 
%                       read from the RSK file.
%
%    [Optional] - pressureThreshold - Minimum pressure difference 
%                       required to detect a profile. The default is
%                       3 dbar, which is the same as the logger. 
%                       Consider reducing the pressure difference for
%                       very shallow profiles.  
%
%                 conductivityThreshold - Threshold value that indicates
%                       whether the sensor is out of water. Default is
%                       0.05 mS/cm.  In very fresh water it may help to
%                       reduce this value.
%
%                 schedule - schedule to use for profile detection.
%                       Default is 'default', which is passed through to
%                       RSKfindprofiles. Here 'default' is a reserved
%                       selector, not a literal label: it resolves to the
%                       schedule with the most non-NaN Pressure samples,
%                       then Sea Pressure, then the generic default
%                       schedule (most Conductivity, then Temperature,
%                       then schedule 1). Can also be a schedule name
%                       (char).
% Outputs:
%    RSK - RSK structure containing individual casts as each element in the
%          data field.
%
% Example:
%    rsk = RSKopen('profiles.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKtimeseries2profiles(rsk,'pressureThreshold',5);
%
% See also: RSKreadprofiles, RSKfindprofiles.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


rsksettings = RSKsettings;

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'pressureThreshold', rsksettings.pressureThreshold, @isnumeric);
addParameter(p, 'conductivityThreshold', rsksettings.conductivityThreshold, @isnumeric);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
pressureThreshold = p.Results.pressureThreshold;
conductivityThreshold = p.Results.conductivityThreshold;
schedule = p.Results.schedule;


checkDataField(RSK)
if length(RSK.dataArrays{1}) ~= 1 || isfield(RSK.dataArrays{1},'direction') || isfield(RSK.dataArrays{1},'profilenumber')
    RSKerror('RSK structure already has profiles.')
end

[RSK,hasProfile] = RSKfindprofiles(RSK,'pressureThreshold',pressureThreshold,'conductivityThreshold',conductivityThreshold,'schedule',schedule);

if ~hasProfile
    return
end

direction = RSK.profiles.order;
hasDescription = isfield(RSK.region,'description');
ProfileRegionID = strcmpi({RSK.region.type},'PROFILE') == 1;
CastRegionID = strcmpi({RSK.region.type},'CAST') == 1;

alltstart = [];
alltend = [];
for dir = direction
    castdir = [dir{1} 'cast'];
    alltstart = [alltstart; RSK.profiles.(castdir).tstart];
    alltend = [alltend; RSK.profiles.(castdir).tend];
end
alltstart = sort(alltstart);
alltend = sort(alltend);

castidx = 1:length(alltstart);
RSK.profiles.originalindex = castidx;

dir2fill = cell(length(castidx),1); % append data.direction to each cast
pronum2fill = zeros(size(castidx));
if size(RSK.profiles.order, 2) == 1
    dir2fill(:) = direction;
    pronum2fill = castidx;
    if hasDescription
        description2fill(:) = {RSK.region(ProfileRegionID).description};
    end
else
    dir2fill(1:2:end) = direction(1);
    dir2fill(2:2:end) = direction(2);
    pronum2fill(1:2:end) = 1:round(length(castidx)/2);   
    for j = 2:2:length(pronum2fill)
        pronum2fill(j) = pronum2fill(j-1);
    end      
    if hasDescription
        description2fill(:) = {RSK.region(CastRegionID).description};
    end
end

data(length(castidx)).tstamp = [];
data(length(castidx)).values = [];
data(length(castidx)).direction = [];
data(length(castidx)).profilenumber = [];
if hasDescription, 
    data(length(castidx)).description = []; 
end

for scheduleId = 1:RSK.scheduleNumber
    temp = RSK.dataArrays{scheduleId};

    k = 1;
    for ndx = castidx    
        [~, ind_start] = min(abs(temp.tstamp - alltstart(ndx)));
        while temp.tstamp(ind_start) < alltstart(ndx) && ind_start < length(temp.tstamp)
            ind_start = ind_start + 1;
        end
        
        [~, ind_end] = min(abs(temp.tstamp - alltend(ndx)));
        while temp.tstamp(ind_end) > alltend(ndx) && ind_end > 1
            ind_end = ind_end - 1;
        end
      
        data(k).tstamp = temp.tstamp(ind_start:ind_end);
        data(k).values = temp.values(ind_start:ind_end,:);
        data(k).direction = dir2fill{k};
        data(k).profilenumber = pronum2fill(k);
        if hasDescription, 
            data(k).description = description2fill(k); 
        end    
        k = k + 1;  
    end

    data(cellfun(@isempty,{data.tstamp})) = [];
    RSK.dataArrays{scheduleId} = data;

end

% Option D: sync RSK.data snapshot at function exit
RSK.data = RSK.dataArrays{1};

RSK = sortdataid(RSK);

end
