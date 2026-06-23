function [RSK] = RSKderivesigma(RSK, varargin)

% RSKderivesigma - Calculate potential density anomaly using TEOS-10 or
% seawater library.
%
% Syntax: [RSK] = RSKderivesigma(RSK, [OPTIONS])
%
% The result is added to the RSK data structure, and the channel list is
% updated. When using TEOS-10 library, the workflow of the function is
% as below:
%
% 1, Calculate absolute salinity (SA) if it doesn't exist
%    a) When latitude and longitude data are available (either from
%    optional input or station data in RSK.data.latitude/longitude), the
%    function will call SA = gsw_SA_from_SP(salinity,seapressure,lon,lat)
%    b) When latitude and longitude data are absent, the function will call
%    SA = gsw_SR_from_SP(salinity) assuming that reference salinity equals
%    absolute salinity approximately.
% 2, Calculate conservative temperature (CT) if it doesn't exist
%    CT = gsw_CT_from_t(absolute salinity,temperature,seapressure)
% 3, Calculate potential density anomaly (sigma0)
%    sigma0 = gsw_sigma0(absolute salinity,conservative temperature)
%
% Dependencies: this function needs populated Salinity and Sea Pressure
% channels. Salinity is never auto-derived, so an absent or entirely-NaN
% Salinity channel raises an error (derive it first with
% RSKderivesalinity). Sea pressure, if absent, is auto-derived via
% RSKderiveseapressure with the default atmospheric pressure and a warning
% is issued; if it exists but is entirely NaN, an error is raised instead.
% On v3.x files, where derived columns are pre-created as all-NaN, derive
% in order: RSKderiveseapressure -> RSKderivesalinity -> RSKderivesigma.
%
% Note: When geographic information are both available from optional inputs
% and RSK.data structure, the optional inputs will override. The inputs
% latitude/longitude must be either a single value of vector of the same
% length of RSK.data.
%
% Inputs:
%   [Required] - RSK - Structure containing the logger metadata and data
%
%   [Optional] - seawaterLibrary - Specify which library to use, should
%                be either 'TEOS-10' or 'seawater', default is TEOS-10
%
%              - latitude - Latitude in decimal degrees north [-90 ... +90]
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
%    RSK - Updated structure containing potential density anomaly.
%
% See also: RSKderivesalinity.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


    rsksettings = RSKsettings;

    validSeawaterLibrary = {'TEOS-10','seawater'};
    checkSeawaterLibrary = @(x) any(validatestring(x,validSeawaterLibrary));

    p = inputParser;
    addRequired(p, 'RSK', @isstruct);
    addParameter(p, 'seawaterLibrary', rsksettings.seawaterLibrary, checkSeawaterLibrary);
    addParameter(p, 'latitude', [], @isnumeric);
    addParameter(p, 'longitude', [], @isnumeric);
    addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
    parse(p, RSK, varargin{:})

    RSK = p.Results.RSK;
    seawaterLibrary = p.Results.seawaterLibrary;
    latitude = p.Results.latitude;
    longitude = p.Results.longitude;
    schedules = p.Results.schedules;

    schedule_list = getscheduleslist(RSK,schedules);

    checkDataField(RSK)
    checkSeawaterLibraryExistence(seawaterLibrary)

    requiresalinity(RSK);
    [RSK, SPcol] = getseapressure(RSK);
    Tcol = getchannelindex(RSK, 'Temperature');
    Scol = getchannelindex(RSK, 'Salinity');

    hasSA = any(strcmp({RSK.channels.longName}, 'Absolute Salinity'));
    if hasSA
        SAcol = getchannelindex(RSK, 'Absolute Salinity');
    else
        SAcol = []; % Initialize as empty if not found
    end

    hasCT = any(strcmp({RSK.channels.longName}, 'Conservative Temperature'));
    if  hasCT
        CTcol = getchannelindex(RSK, 'Conservative Temperature');
    else
        CTcol = []; % Initialize as empty if not found
    end

    channel_list = casttovector(Tcol,Scol,SPcol,SAcol,CTcol);
    channel_list = channel_list(~cellfun(@isempty, num2cell(channel_list)));

    RSK = addchannelmetadata(RSK, 'shortName','dden00', 'longName','Density Anomaly','units', 'kg/m^3', 'unitsPlainText','kg.m-3');

    DAcol = getchannelindex(RSK, 'Density Anomaly');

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
            T = data(ndx).values(:,Tcol);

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

            if strcmpi(seawaterLibrary,'TEOS-10')
                [lat,lon] = getGeo(RSK,ndx,latitude,longitude,scheduleId);

                if hasSA
                    SA = data(ndx).values(:,SAcol);
                else
                    SA = deriveSA(S,SP,lat,lon);
                end

                if hasCT
                    CT = data(ndx).values(:,CTcol);
                else
                    CT = gsw_CT_from_t(SA,T,SP);
                end

                DA = gsw_sigma0(SA,CT);
            else
                dens = sw_pden(S,T,SP,0);
                DA = dens - 1000;
            end

            RSK.dataArrays{scheduleId}(ndx).values(:, DAcol) = DA;
        end

        logentry = sprintf('Potential density anomaly%s derived using %s library.', scheduletag(RSK, scheduleId), seawaterLibrary);
        RSK = RSKappendtolog(RSK, logentry);

    end

    RSK = appendnanchannel(RSK, schedule_list, DAcol);

    % Option D: sync RSK.data snapshot at public function exit
    RSK.data = RSK.dataArrays{1};

    end
