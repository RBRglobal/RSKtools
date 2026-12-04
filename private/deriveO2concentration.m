function RSK = deriveO2concentration(RSK, varargin)

% deriveO2concentration - Derive O2 concentration from measured O2
% saturation using equation from R.F.Weiss 1970.
%
% Syntax: [RSK] = deriveO2concentration(RSK,[OPTIONS])
%
% Inputs:
%    [Required] - RSK - Structure containing measured O2 saturation in unit
%                       of %.
%
%    [Optional] - unit - Unit of derived O2 concentration. Valid inputs
%                       include umol/l, ml/l and mg/l. Default is umol/l.
%
%                 schedules - schedule(s) to derive for. Default is 'all'.
%                 Can be 'all', 'default', a schedule label string,
%                 numeric schedule ID/vector, or a cell array of label
%                 strings / numeric IDs. Here 'default' is the reserved
%                 generic default selector, not a literal label: it
%                 resolves to the schedule with the most non-NaN
%                 Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Structure containing derived O2 concentration in specified unit.
%
% Example:
%    rsk = deriveO2concentration(rsk, 'unit', 'ml/l')
%
% See also: RSKderiveO2, deriveO2saturation.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-12-04



validUnits = {'umol/l', 'umol/L','ml/l','ml/L','mg/l','mg/L'};
checkUnit = @(x) any(validatestring(x,validUnits));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'unit', 'umol/l', checkUnit);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
unit = p.Results.unit;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);

requiresalinity(RSK);

% Find temperature and salinity data column
TCol = getchannelindex(RSK,'Temperature');
SCol = getchannelindex(RSK,'Salinity');
O2SCol = o2channelindex(RSK, 'saturation');

if ~any(O2SCol)
    RSKerror('RSK file does not contain any O2 saturation channel.')
end

switch lower(unit)
    case 'umol/l'
        unitPlainText = 'umol/l';
    otherwise
        unitPlainText = unit;
end

channel_list = casttovector(TCol,SCol,O2SCol);

% The concentration channel has one unit for every schedule. Changing it while
% other schedules keep values in the old unit would mislabel those values.
unitChanges = false;
existingCol = o2channelindex(RSK, 'concentration');
if ~isempty(existingCol)
    existingUnit = RSK.channels(existingCol).units;
    unitChanges = ~strcmp(normaliseunit(existingUnit), normaliseunit(unit));
end
if unitChanges
    for sid = setdiff(1:numel(RSK.dataArrays), schedule_list)
        casts = RSK.dataArrays{sid};
        for ndx = 1:numel(casts)
            if size(casts(ndx).values, 2) >= existingCol && any(isfinite(casts(ndx).values(:,existingCol)))
                RSKerror(sprintf(['O2 concentration is already in %s for schedules not selected here. ' ...
                    'Derive it in %s for all schedules, or keep %s.'], existingUnit, unit, existingUnit));
            end
        end
    end
end

k=3;
for c = O2SCol
    % Reuse the existing concentration channel if present (overwrite in
    % place, like pyrsktools); only create one when none exists.
    O2CCol = o2channelindex(RSK, 'concentration');
    if isempty(O2CCol)
        suffix = sum(strncmpi('Dissolved O2',{RSK.channels.longName},12)) + 1;
        RSK = addchannelmetadata(RSK, 'shortName','ddox00','longName', ['Dissolved O2' num2str(suffix)], 'units',unit, 'unitsPlainText',unitPlainText);
        O2CCol = getchannelindex(RSK, ['Dissolved O2' num2str(suffix)]);
    end
    % A reused channel keeps its old metadata; relabel it with the unit its
    % data is about to be written in.
    if unitChanges
        [RSK.channels(O2CCol).units] = deal(unit);
        [RSK.channels(O2CCol).unitsPlainText] = deal(unitPlainText);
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
            oxsat = data(ndx).values(:,c);
            oxcon = sat2con_Weiss(oxsat, temp, sal, unit);
            RSK.dataArrays{scheduleId}(ndx).values(:,O2CCol) = oxcon;
        end
        logentry = sprintf('O2 concentration%s in unit of %s is derived from measured O2 saturation.', scheduletag(RSK, scheduleId), unit);
        RSK = RSKappendtolog(RSK, logentry);
    end
    k=k+1;
end



RSK = appendnanchannel(RSK, schedule_list, O2CCol);

%% Nested function - compare units regardless of case and micro sign
function u = normaliseunit(u)
    u = lower(strrep(strrep(u, char(181), 'u'), char(956), 'u'));
end

%% Nested function - derive concentration using Weiss equation
function oxcon = sat2con_Weiss(oxsat, temp, sal, unit)

    a1 = -173.42920; a2 = 249.63390; a3 = 143.34830; a4 = -21.84920;
    b1 = -0.0330960; b2 = 0.0142590; b3 = -0.00170;

    temp = (temp * 1.00024 + 273.15) /100.0;
    oxconmll = oxsat.* exp(a1 + a2 ./ temp + a3 * log(temp) + a4 * temp + sal.* (b1 + b2 * temp + b3 * temp .* temp)) /100.0;
    switch lower(unit)
        case 'umol/l'
            oxcon = 44.659 * oxconmll; % default, convert to umol/l
        case 'ml/l'
            oxcon = oxconmll; % ml/l
        case 'mg/l'
            oxcon = 1.4276 * oxconmll; % convert to mg/l
    end
end

end
