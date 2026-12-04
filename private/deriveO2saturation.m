function RSK = deriveO2saturation(RSK,varargin)

% deriveO2saturation - Derive O2 saturation from measured O2 concentration
% using equation from Garcia and Gordon, 1992.
%
% Syntax: [RSK] = deriveO2saturation(RSK)
%
% Inputs:
%    [Required] - RSK - Structure containing measured O2 concentration in unit of
%                 umol/l, ml/l or mg/l.
%
%    [Optional] - schedules - schedule(s) to derive for. Default is 'all'.
%                 Can be 'all', 'default', a schedule label string,
%                 numeric schedule ID/vector, or a cell array of label
%                 strings / numeric IDs. Here 'default' is the reserved
%                 generic default selector, not a literal label: it
%                 resolves to the schedule with the most non-NaN
%                 Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Structure containing derived O2 saturation in unit of %.
%
% Example:
%    rsk = deriveO2saturation(rsk)
%
% See also: RSKderiveO2, deriveO2concentration.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-12-04

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);


requiresalinity(RSK);

% Find temperature and salinity data column
TCol = getchannelindex(RSK,'Temperature');
SCol = getchannelindex(RSK,'Salinity');
O2CCol = o2channelindex(RSK, 'concentration');


if ~any(O2CCol)
    RSKerror('RSK file does not contain any O2 concentration channel.')
end

channel_list = casttovector(TCol,SCol,O2CCol);

k=3;
for c = O2CCol
    % Reuse the existing saturation channel if present (overwrite in place,
    % like pyrsktools); only create one when none exists.
    O2SCol = o2channelindex(RSK, 'saturation');
    if isempty(O2SCol)
        suffix = sum(strncmpi('Dissolved O2',{RSK.channels.longName},12)) + 1;
        RSK = addchannelmetadata(RSK, 'shortName','ddox01', 'longName',['Dissolved O2' num2str(suffix)], 'units','%', 'unitsPlainText','%');
        O2SCol = getchannelindex(RSK, ['Dissolved O2' num2str(suffix)]);
    end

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
            temp = data(ndx).values(:,TCol);
            sal = data(ndx).values(:,SCol);
            oxcon = data(ndx).values(:,c);
            unit = RSK.channels(c).units;
            oxsat = con2sat_GG(oxcon, temp, sal, unit);
            RSK.dataArrays{scheduleId}(ndx).values(:,O2SCol) = oxsat;
        end
        logentry = sprintf('O2 saturation%s in unit of %s is derived from measured O2 concentration.', scheduletag(RSK, scheduleId), unit);
        RSK = RSKappendtolog(RSK, logentry);
    end
    k=k+1;
end

RSK = appendnanchannel(RSK, schedule_list, O2SCol);

%% Nested function - derive saturation using Gorcia and Gordon equation
function oxsat = con2sat_GG(oxcon, temp, sal, unit)

    ga0 = 2.00856; ga1 = 3.22400; ga2 = 3.99063; ga3 = 4.80299; ga4 = 9.78188e-1; ga5 = 1.71069;
    gb0 = -6.24097e-3; gb1 = -6.93498e-3; gb2 = -6.90358e-3; gb3 = -4.29155e-3;
    gc0 = -3.11680e-7;

    temp = log((298.15 - temp) ./ (273.15 + temp));
    coef = ga0 + temp .* (ga1 + temp .* (ga2 + temp .* (ga3 + temp .* (ga4 + ga5 * temp)))) ...
           + sal .* (gb0 + temp .* (gb1 + temp .* (gb2 + temp * gb3))) ...
           + sal .* sal * gc0;
    coef = exp(coef);

    % The unit comes from the concentration channel, which may carry the
    % micro sign (e.g. 'µmol/L'); normalise it (micro -> 'u', lower case)
    % before matching so it is recognised like the ASCII 'umol/l'.
    unit = strrep(strrep(lower(unit), char(181), 'u'), char(956), 'u');
    % coef is the saturated concentration in ml/l (Garcia and Gordon
    % combined fit), so saturation (%) = 100 * concentration[ml/l] / coef.
    switch unit
        case 'umol/l'
            oxsat = (2.2414) * oxcon ./ coef;
        case 'ml/l'
            oxsat = 100 * oxcon ./ coef;
        case 'mg/l'
            % mg/l -> ml/l: divide by the O2 density used for the forward conversion
            oxsat = (100/1.4276) * oxcon ./ coef;
        otherwise
            RSKerror('O2 concentration channel must be in unit of umol/l, ml/l or mg/l.')
    end
end

end
