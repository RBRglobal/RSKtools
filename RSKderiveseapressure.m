function RSK = RSKderiveseapressure(RSK, varargin)

% RSKderiveseapressure - Calculate sea pressure.
%
% Syntax:  [RSK] = RSKderiveseapressure(RSK, [OPTIONS])
%
% Derives sea pressure and fills all of data's elements and channel
% metadata. If sea pressure already exists, it recalculates it and
% overwrites that data column.
%
% If no pressure channel (Pressure or BPR pressure) is available, sea
% pressure is set to 0 and a warning is issued. This is also the function
% that the dependency guard (see getseapressure) auto-calls when a derive
% function needs sea pressure but the channel is absent.
%
% Inputs:
%    [Required] - RSK - Structure containing the logger metadata and data
%
%    [Optional] - patm - Atmospheric Pressure. Default is 10.1325 dbar.
%                 It may be a scalar (used for every selected schedule), a
%                 vector (a per-sample atmospheric pressure for a single
%                 selected schedule; the schedule must not have a profile
%                 structure and the vector length must match its data), or a
%                 cell array with one entry (scalar or vector) per selected
%                 schedule.
%
%                 schedules - schedule(s) to derive for. Default is 'all'.
%                 Can be 'all', 'default', a schedule label string,
%                 or a cell array of label
%                 strings. Here 'default' is the reserved
%                 generic default selector, not a literal label: it
%                 resolves to the schedule with the most non-NaN
%                 Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Structure containing the sea pressure data.
%
% See also: getseapressure, RSKplotprofiles.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'patm', [], @(x) isnumeric(x) || iscell(x));
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
patm = p.Results.patm;
schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);
checkDataField(RSK)

try
    Pcol = getchannelindex(RSK, 'Pressure');
catch
    try
        Pcol = getchannelindex(RSK, 'BPR pressure');
    catch
        RSKwarning('There is no pressure channel available, sea pressure is set to 0.')
        Pcol = 0;
    end
end

channel_list = casttovector(Pcol);

% Fetch the required data for each schedule. With no pressure channel (Pcol == 0,
% sea pressure is set to zeros below) there is nothing to cross-fill, and the
% sentinel column index 0 is an invalid index inside getrefdataset/filldataset --
% so fall back to the raw per-schedule datasets.
if RSK.scheduleNumber > 1 && Pcol ~= 0
    dataref = getrefdataset(RSK, channel_list);
    data_list = filldataset(RSK, schedule_list, channel_list, dataref);
else
    data_list = arrayfun(@(s) RSK.dataArrays{s}, schedule_list, 'UniformOutput', false);
end

% Resolve patm into one value (scalar or per-sample vector) per schedule.
patm_list = resolvepatm(RSK, patm, schedule_list, data_list);

% Compute for each schedule
for i = 1:numel(data_list)
    data = data_list{i};
    scheduleId = schedule_list(i);
    patm_i = patm_list{i};

    RSK = addchannelmetadata(RSK, 'shortName','pres08', 'longName','Sea Pressure', 'units','dbar', 'unitsPlainText', 'dbar');
    SPcol = getchannelindex(RSK, 'Sea Pressure');

    castidx = getdataindex(RSK,'scheduleId',scheduleId);
    for ndx = castidx
        if Pcol == 0
            seapressure = zeros(size(data(ndx).values(:,1)));
        else
            seapressure = data(ndx).values(:, Pcol) - patm_i;
        end

        RSK.dataArrays{scheduleId}(ndx).values(:, SPcol) = seapressure;
    end

    if isscalar(patm_i)
        logentry = sprintf('Sea pressure%s calculated using an atmospheric pressure of %.2f dbar.', scheduletag(RSK, scheduleId), patm_i);
    else
        logentry = sprintf('Sea pressure%s calculated using a variable atmospheric pressure.', scheduletag(RSK, scheduleId));
    end
    RSK = RSKappendtolog(RSK, logentry);

end

RSK = appendnanchannel(RSK, schedule_list, SPcol);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
