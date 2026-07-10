function [RSK] = RSKderiveA0A(RSK,varargin)

% RSKderiveA0A - apply the RBRquartz3 BPR|zero internal barometer
% readings to correct for drift in the marine Digiquartz pressure
% readings using the A-zero-A method.
%
% Syntax:  [RSK] = RSKderiveA0A(RSK)
%
% RSKderiveA0A uses the A-zero-A technique to correct drift in the
% Digiquartz pressure gauge(s). This is done by periodically
% switching the applied pressure that the gauge measures from seawater
% to the atmospheric conditions inside the housing. The drift in
% quartz sensors is proportional to the full-scale rating, so a
% reference barometer - with hundreds of times less drift than the
% marine gauge - is used to determine the behaviour of the marine
% pressure measurements.
%
% The A-zero-A technique, as implemented in RSKderiveA0A, works as
% follows.  The barometer pressure and the Digiquartz pressure(s) are
% averaged over the last 30 s of each internal pressure calibration
% cycle. Using the final 30 s ensures that the transient portion
% observed after the valve switches is not included in the drift
% calculation.  The averaged Digiquartz pressures are subtracted from
% the averaged barometer pressure, and these values are linearly
% interpolated onto the original timestamps to form the pressure
% correction.  The drift-corrected pressure is the sum of the measured
% Digiquartz pressure plus the drift correction.
%
% Inputs:
%    [Required] - RSK - Structure containing the RBRQuartz3
%                 BPR|zero calibrated Digiquartz and barometer pressure values
%
%    [Optional] - schedules - schedule(s) to derive for. Default is 'all'.
%                 Can be 'all', 'default', a schedule label string,
%                 or a cell array of label
%                 strings. Here 'default' is the reserved
%                 generic default selector, not a literal label: it
%                 resolves to the schedule with the most non-NaN
%                 Conductivity samples, then Temperature, then schedule 1.
%
% Outputs:
%    RSK - Structure with two channels added per Digiquartz gauge: a
%          corrected-pressure channel ('BPR corrected pressure',
%          shortName 'dbpr00') holding the drift-corrected Digiquartz
%          pressure(s), and a pressure-drift channel ('Pressure drift',
%          shortName 'drft00') holding the applied drift correction.
%
% See also: RSKderiveBPR
%
%
% Example:
%    rsk = RSKopen('BPR_AOA_file.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKderiveBPR(rsk);
%    rsk = RSKderiveA0A(rsk);
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-02

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;

schedules = p.Results.schedules;

schedule_list = getscheduleslist(RSK,schedules);



%% extract the valve events timestamps.  start and end of Patm phase
tstart = rsktime2datenum([RSK.region.tstamp1]);
tend = rsktime2datenum([RSK.region.tstamp2]);



bpr_ind = find(strcmp({RSK.channels.shortName},'bpr_08'));

if isempty(bpr_ind),
    RSKerror('No derived Digiquartz pressure channel found.  See RSKderiveBPR.m')
end


nbpr = length(bpr_ind);

n = 1; % for enumerating long names when instrument has multiple BPRs
pcorCols = []; driftCols = []; % collect each sensor's derived columns for NaN-padding


% loop over Digiquartz pressure records (some A0As have two)

for j=1:nbpr,

    i0 = getchannelindex(RSK,'Barometer pressure');
    i1 = bpr_ind(j);
    channel_list = casttovector(i0,i1);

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

        [p0,p1,t30] = deal(NaN(size(tend)));

        % get the mean pressure values from the 30 second window
        for k=1:length(tend)

            kk = data.tstamp>=tend(k) - 31/86400 & ...
                data.tstamp<=tend(k) - 01/86400;

            t30(k)= min(data.tstamp(kk)) + 15/86400;
            p0(k) = mean(data.values(kk,i0));
            p1(k) = mean(data.values(kk,i1));

        end

        % pressure correction term to be added to measured pressure
        pcorr = interp1(t30,p0 - p1,data.tstamp);


        % NaN the Patm parts of the pressure correction (to match Ruskin)
        for k=1:length(tstart),
            kk = data.tstamp>=tstart(k) & data.tstamp<=tend(k);
            pcorr(kk) = NaN;
        end

        bpr_corr = data.values(:,i1) + pcorr;

        % channel long and short names for pressure drift
        drift_long_name = 'Pressure drift';
        drift_short_name= 'drft00';
        drift_units     = 'dbar';
        drift_unitsPlainText = 'dbar';

        % channel long and short names for corrected pressure
        pres_long_name = 'BPR corrected pressure';
        pres_short_name= 'dbpr00';
        pres_units     = 'dbar';
        pres_unitsPlainText = 'dbar';

        % enumerate the BPR long names when multiple sensors are present
        if nbpr>1,
            pres_long_name = strcat(pres_long_name,num2str(n));
            drift_long_name= strcat(drift_long_name,num2str(n));
            n = n + 1;
        end

        % add channel metadata to rsk
        RSK = addchannelmetadata(RSK,'shortName',pres_short_name,'longName',pres_long_name, 'units',pres_units, 'unitsPlainText', pres_unitsPlainText);
        RSK = addchannelmetadata(RSK,'shortName',drift_short_name,'longName',drift_long_name,'units',drift_units,'unitsPlainText',drift_unitsPlainText);

        [pcor_col,drift_col] = getchannelindex(RSK, {pres_long_name,drift_long_name});

        % insert pressure correction and corrected pressure into data table
        RSK.dataArrays{scheduleId}.values(:,pcor_col) = bpr_corr;
        RSK.dataArrays{scheduleId}.values(:,drift_col) = pcorr;

        logentry = sprintf('BPR pressure(s)%s corrected for drift using barometer readings.', scheduletag(RSK, scheduleId));
        RSK = RSKappendtolog(RSK, logentry);
    end
    % remember this sensor's derived columns so every sensor (not just the
    % last) is NaN-padded on schedules outside schedule_list below.
    pcorCols(end+1) = pcor_col;
    driftCols(end+1) = drift_col;
end
for c = [pcorCols driftCols]
    RSK = appendnanchannel(RSK, schedule_list, c);
end

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
