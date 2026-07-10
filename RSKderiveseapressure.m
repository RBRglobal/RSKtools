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
%    [Optional] - patm - Atmospheric Pressure. When empty (default) and an
%                 imported barometer is attached (see RSKimportbarometer),
%                 the barometer's per-sample applied atmospheric pressure is
%                 used; otherwise the instrument's atmospheric pressure
%                 parameter, or 10.1325 dbar. It may also be given
%                 explicitly (the barometer is then bypassed) as a scalar
%                 (used for every selected schedule), a vector (a per-sample
%                 atmospheric pressure for a single selected schedule; the
%                 schedule must not have a profile structure and the vector
%                 length must match its data), or a cell array with one
%                 entry (scalar or vector) per selected schedule.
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
% See also: RSKimportbarometer, RSKremovebarometer, getseapressure, RSKplotprofiles.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-07-09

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

% When patm is not given and an imported barometer is attached (see
% RSKimportbarometer), derive sea pressure with the barometer's per-sample
% applied atmospheric pressure. The barometer series is joined onto each
% schedule's timestamps by true UTC millisecond -- the same key it was
% imported with; samples without a matching barometer reading (e.g.
% schedules other than the corrected one) get NaN.
usebarometer = isempty(patm) && isfield(RSK, 'barometer') && ~isempty(RSK.barometer) ...
    && isfield(RSK, 'barometerData') && ~isempty(RSK.barometerData);
if isempty(patm) && isfield(RSK, 'barometer') && ~isempty(RSK.barometer) && ~usebarometer
    % A barometer is attached but barometerData is empty (partial/hand-edited
    % file): fall back to the constant-atmosphere path instead of erroring.
    RSKwarning(['A barometer is attached but barometerData is empty; deriving sea ' ...
                'pressure with constant atmospheric pressure instead.']);
end
if usebarometer
    offsetms = readoffsetfromutcms(RSK, []);
    % Constant default atmospheric pressure (instrument parameter, else
    % 10.1325 dbar), used as the fallback for a pressure-bearing schedule the
    % barometer does not cover (see the cast loop below).
    defaultpatm = getatmosphericpressure(RSK);
else
    % Resolve patm into one value (scalar or per-sample vector) per schedule.
    patm_list = resolvepatm(RSK, patm, schedule_list, data_list);
end

% Compute for each schedule
for i = 1:numel(data_list)
    data = data_list{i};
    scheduleId = schedule_list(i);
    if usebarometer
        patm_i = [];   % joined per data element inside the cast loop below
    else
        patm_i = patm_list{i};
    end

    RSK = addchannelmetadata(RSK, 'shortName','pres08', 'longName','Sea Pressure', 'units','dbar', 'unitsPlainText', 'dbar');
    SPcol = getchannelindex(RSK, 'Sea Pressure');

    castidx = getdataindex(RSK,'scheduleId',scheduleId);
    for ndx = castidx
        if Pcol == 0
            seapressure = zeros(size(data(ndx).values(:,1)));
        else
            if usebarometer
                patm_i = barometerpatm(RSK, data(ndx).tstamp, offsetms);
                % barometerData holds only the corrected schedule's timestamps,
                % so a second pressure-bearing schedule joins to all-NaN patm.
                % Fall back to the constant default atmospheric pressure for the
                % unmatched samples so its sea pressure is left uncorrected
                % rather than all-NaN (RSKTOOLS-482 review).
                pcolvals = data(ndx).values(:, Pcol);
                nanmask = isnan(patm_i);
                if any(nanmask) && any(isfinite(pcolvals))
                    patm_i(nanmask) = defaultpatm;
                end
            end
            seapressure = data(ndx).values(:, Pcol) - patm_i;
        end

        RSK.dataArrays{scheduleId}(ndx).values(:, SPcol) = seapressure;
    end

    if usebarometer
        logentry = sprintf('Sea pressure%s derived using imported barometer.', scheduletag(RSK, scheduleId));
    elseif isscalar(patm_i)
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


%% ========================================================================
function patmvec = barometerpatm(RSK, tstamp, offsetms)
    % Per-sample applied atmospheric pressure joined from RSK.barometerData
    % on true UTC milliseconds (the key the barometer was imported with:
    % round(datenum2rsktime(tstamp)) + offsetms; both sides are exact ms
    % doubles). Timestamps without a matching barometer reading get NaN.
    key = round(datenum2rsktime(tstamp(:))) + offsetms;
    patmvec = nan(numel(key), 1);
    [found, loc] = ismember(key, RSK.barometerData.tstamp_ms(:));
    patmvec(found) = RSK.barometerData.pressure(loc(found));
end
