function [RSK] = RSKderiveSA(RSK, varargin)

% RSKderiveSA - Calculate absolute salinity.
%
% Syntax: [RSK] = RSKderiveSA(RSK, [OPTIONS])
%
% Derives absolute salinity using the TEOS-10 GSW toolbox
% (http://www.teos-10.org/software.htm). The result is added to the RSK
% data structure, and the channel list is updated. The function acts
% differently depending on if GPS information is available:
%
% a) When latitude and longitude data are available (either from
% optional input or station data in RSK.data.latitude/longitude), the
% function will call SA = gsw_SA_from_SP(salinity,seapressure,lon,lat)
%
% b) When latitude and longitude data are absent, the function will call
% SA = gsw_SR_from_SP(salinity) assuming that reference salinity equals
% absolute salinity approximately.
%
% Dependencies: this function needs populated Salinity and Sea Pressure
% channels. Salinity is never auto-derived, so an absent or entirely-NaN
% Salinity channel raises an error (derive it first with
% RSKderivesalinity). Sea pressure, if absent, is auto-derived via
% RSKderiveseapressure with the default atmospheric pressure and a warning
% is issued; if it exists but is entirely NaN, an error is raised instead.
% On v3.x files, where derived columns are pre-created as all-NaN, derive
% in order: RSKderiveseapressure -> RSKderivesalinity -> RSKderiveSA.
%
% Note: When geographic information are both available from optional inputs
% and RSK.data structure, the optional inputs will override. The inputs
% latitude/longitude must be either a single value or vector of the same
% length of RSK.data.
%
% Inputs:
%   [Required] - RSK - Structure containing the logger metadata and data
%
%   [Optional] - latitude - Latitude in decimal degrees north [-90 ... +90]
%
%              - longitude - Longitude in decimal degrees east [-180 ... +180]
%
%                schedules - schedule(s) to derive for. Default is 'all'.
%                Can be 'all', 'default', a schedule label string,
%                or a cell array of label
%                strings. Here 'default' is the reserved
%                generic default selector, not a literal label: it
%                resolves to the schedule with the most non-NaN
%                Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Updated structure containing absolute salinity.
%
% See also: RSKderivesigma, RSKderivetheta.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'latitude', [], @isnumeric);
addParameter(p, 'longitude', [], @isnumeric);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
latitude = p.Results.latitude;
longitude = p.Results.longitude;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

hasTEOS = ~isempty(which('gsw_SA_from_SP'));
if ~hasTEOS
    RSKerror('Must install TEOS-10 toolbox. Download it from here: http://www.teos-10.org/software.htm');
end

checkDataField(RSK)

requiresalinity(RSK);
[RSK, SPcol] = getseapressure(RSK);
Scol = getchannelindex(RSK, 'Salinity');
channel_list = casttovector(Scol,SPcol);

RSK = addchannelmetadata(RSK, 'shortName','sal_02', 'longName','Absolute Salinity', 'units','g/kg', 'unitsPlainText','g/kg');
SAcol = getchannelindex(RSK, 'Absolute Salinity');

% Fetch the required data for each schedule
if RSK.scheduleNumber > 1
    dataref = getrefdataset(RSK, channel_list);
    data_list = filldataset(RSK, schedule_list, channel_list, dataref);
else
    data_list = {RSK.dataArrays{1}};
end

% Compute for each schedule
for i = 1:numel(data_list)
    data = data_list{i};
    scheduleId = schedule_list(i);

    castidx = getdataindex(RSK,'scheduleId',scheduleId);
    for ndx = castidx
        SP = data(ndx).values(:,SPcol);
        S = data(ndx).values(:,Scol);

        if isvector(latitude) && length(latitude) > 1
            if  length(data.tstamp) ~= length(latitude)
                RSKerror('Length of RSK data%s and input latitude do not match, please shape input latitude.', scheduletag(RSK, scheduleId, 'in'))
            end
        end

        if isvector(longitude) && length(longitude) > 1
            if  length(data.tstamp) ~= length(longitude)
                RSKerror('Length of RSK data%s and input longitude do not match, please shape input longitude.', scheduletag(RSK, scheduleId, 'in'))
            end
        end

        [lat,lon] = getGeo(RSK,ndx,latitude,longitude,scheduleId);

        SA = deriveSA(S,SP,lat,lon);

        RSK.dataArrays{scheduleId}(ndx).values(:,SAcol) = SA;
    end

logentry = sprintf('Absolute salinity%s derived using TEOS-10 GSW toolbox.', scheduletag(RSK, scheduleId));
RSK = RSKappendtolog(RSK, logentry);

end

RSK = appendnanchannel(RSK, schedule_list, SAcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
