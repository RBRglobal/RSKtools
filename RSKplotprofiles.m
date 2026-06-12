function varargout = RSKplotprofiles(RSK, varargin)

% RSKplotprofiles - Plot summaries of logger data as profiles.
%
% Syntax:  [OPTIONS] = RSKplotprofiles(RSK, [OPTIONS])
% 
% Plots profiles from automatically detected casts. The default is to
% plot all the casts of all channels available (excluding pressure,
% sea pressure and depth) against sea pressure, or optionally, depth or 
% pressure. Optionally outputs a matrix of handles to the line objects.
%
% Inputs: 
%    [Required] - RSK - Structure containing the logger metadata and data.
%
%    [Optional] - channel - Variables to plot (e.g., temperature, salinity,
%                        etc). Default is all channel (excluding pressure
%                        and sea pressure).
%
%                 profile - Profile number to plot. Default is to plot 
%                        all detected profiles.
% 
%                 direction - 'up' for upcast, 'down' for downcast or
%                        'both'. Default is to use all directions
%                        available. When choosing 'both', downcasts are
%                        plotted with solid lines and upcasts are plotted
%                        with dashed lines.
% 
%                 reference - Channel plotted on the y axis for each
%                        subplot. Default is sea pressure, option for
%                        depth or pressure.
%
%                 schedules - schedule(s) to plot. Default is 'all'. Can be
%                       'all', 'default', a label string, a flat cell
%                       array of labels to apply to all plotted channels,
%                       or a per-channel cell array such as
%                       {{'wave'},{'wave','continuous'}}.
%                       Here 'default' is the reserved generic default
%                       selector, not a literal label: it resolves to the
%                       schedule with the most non-NaN Conductivity
%                       samples, then Temperature, then schedule 1.
% 
%                 referenceThreshold - points with reference-channel (yaxis) values below this threshold won't be plotted. Can be used to filter out the surface layer.
%
%                 showLegend - toggle the upcast/downcast legend on and off. Default is true.
%
% Outputs:
%     [Optional] - handles - Line object of the plot.
%
%                  axes - Axes object of the plot.
%
% Example:
%    rsk = RSKopen('profiles.rsk');
%    rsk = RSKreadprofiles(rsk, 'direction', 'down');
%    % plot selective downcasts and output handles for customization 
%    hdls = RSKplotprofiles(rsk, 'channel', {'Conductivity', 'Temperature'}, 'profile', [1 5 10]);
%
% See also: RSKreadprofiles, RSKreaddata.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


validDirections = {'down', 'up', 'both'};
checkDirection = @(x) any(validatestring(x,validDirections));

validReference = {'Sea Pressure', 'Depth', 'Pressure'};
checkReference = @(x) any(validatestring(x,validReference));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'channel', 'all')
addParameter(p, 'direction', [], checkDirection);
addParameter(p, 'reference', 'Sea Pressure', checkReference)
addParameter(p, 'schedules', 'all', @(x) ischar(x) || isnumeric(x) || iscell(x));
addParameter(p, 'referenceThreshold', -1000, @isnumeric);
addParameter(p, 'showLegend', true, @islogical);
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
profile = p.Results.profile;
channel = p.Results.channel;
direction = p.Results.direction;
reference = p.Results.reference;
schedules = p.Results.schedules;
referenceThreshold = p.Results.referenceThreshold;
showLegend = p.Results.showLegend;


if ~isfield(RSK,'data')
    RSKerror('The .data structure is missing from your variable. Perhaps you forgot to call RSKreaddata or RSKreadprofiles first?')
else
    if ~isfield(RSK.dataArrays{1},'direction')
        RSKerror('RSK contains no profiles, use RSKreadprofiles first.')
    end
end

chanCol = [];
channels = cellchannelnames(RSK, channel);

scheduleCell = resolveplotschedules(RSK, schedules, numel(channels));

validChanCol = []; 
validScheduleCell = {}; 

for chIndex = 1:length(channels)
    chan = channels{chIndex}; % Extract channel name
    
    % Skip 'Pressure', 'Sea Pressure', 'Depth'
    if ~(strcmp(chan, 'Pressure') || strcmp(chan, 'Sea Pressure') || strcmp(chan, 'Depth'))
        validChanCol = [validChanCol getchannelindex(RSK, chan)];
        validScheduleCell{end+1} = scheduleCell{chIndex}; % Keep corresponding scheduleCell
    end
end

% Update chanCol and scheduleCell
chanCol = validChanCol;
scheduleCell = validScheduleCell;
numchannels = length(chanCol);

if numchannels == 0;
    RSKerror('There are only pressure, sea pressure or depth channel in the rsk file, use RSKplotdata...')
end

castidx = getdataindex(RSK, profile, direction);
if strcmpi(reference, 'Depth')
    ycol = getchannelindex(RSK, 'Depth');
    RSKy = RSK;
elseif strcmpi(reference, 'Pressure');
    ycol = getchannelindex(RSK, 'Pressure');
    RSKy = RSK;
else
    [RSKy, ycol] = getseapressure(RSK);
end

clrs = lines(length(castidx));
pmax = 0;
n = 1;

for chan = chanCol
    subplot(1,numchannels,n)
    
    stepsize = 1;
    
    noninput_both = isempty(direction) && length(RSKy.data) > 1 && RSKy.data(1).profilenumber == RSKy.data(2).profilenumber;
    if strcmp(direction, 'both') || noninput_both % downcast in solid and upcast in dashed line with the same color
        stepsize = 2;
    end
    
    ii = 1;
    for ndx = castidx(1:stepsize:end) 
        handleIndex = 1;
        line1 = '-';
        line2 = '--';

        if stepsize > 1 && strcmp(RSKy.data(1).direction,'up') % first cast is upcast
            line1 = '--';
            line2 = '-';
        end

        for s = scheduleCell{n}
            data = RSK.dataArrays{s};
            ydata = RSKy.dataArrays{s}(ndx).values(:, ycol);

            % Apply reference-channel threshold filter
            validIdx = ydata > referenceThreshold;

            % Only plot if validIdx has at least one true value
            if any(validIdx)
                handles(ii, handleIndex) = plot(data(ndx).values(validIdx, chan), ydata(validIdx), ...
                                                'color', clrs(ii,:), 'linestyle', line1);
                hold on;
                handleIndex = handleIndex + 1;
            end
        end

        if stepsize > 1 && ndx+1 <= max(castidx)
            for s = scheduleCell{n}
                data = RSK.dataArrays{s};
                ydata = RSKy.dataArrays{s}(ndx+1).values(:, ycol);

                % Apply reference-channel threshold filter
                validIdx = ydata > referenceThreshold;

                % Only plot if validIdx has at least one true value
                if any(validIdx)
                    handles(ii+1, handleIndex) = plot(data(ndx+1).values(validIdx, chan), ydata(validIdx), ...
                                                      'color', clrs(ii,:), 'linestyle', line2);
                    handleIndex = handleIndex + 1;
                end
            end
        end
       
        pmax = max([pmax; ydata]);
        ii = ii+1;
        if stepsize > 1, 
            ii = ii+1; 
        end
    end
    axes(n) = gca;
    ylim([0 pmax])
    title(RSK.channels(chan).longName);
    xlabel(RSK.channels(chan).units);
    ylabel([RSKy.channels(ycol).longName ' [' RSKy.channels(ycol).units ']'])
    n = n+1;  
    grid on
end

if showLegend && stepsize > 1 && strcmp(RSKy.data(1).direction,'up')
    legend('upcast','downcast','location','best')
elseif showLegend && stepsize > 1 && strcmp(RSKy.data(1).direction,'down')
    legend('downcast','upcast','location','best')
end

ax = findall(gcf,'type','axes');
set(ax, 'ydir', 'reverse')
linkaxes(ax,'y')
shg

hold off

if nargout == 0
    varargout = {};
else
    varargout{1} = handles;
    varargout{2} = axes;
end

end
