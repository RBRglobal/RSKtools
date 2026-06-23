function varargout = RSKimages(RSK, varargin)

% RSKimages - Plot profiles in a 2D plot.
%
% Syntax:  [OPTIONS] = RSKimages(RSK, [OPTIONS])
% 
% Generates a plot of the profiles over time. The x-axis is time; the
% y-axis is a reference channel. All data elements must have identical
% reference channel samples. Use RSKbinaverage.m to achieve this. The
% function calls RSKgenerate2D to generate data for visualisation and store
% it in RSK.im field. User could make RSK an output if one prefers to alter
% the data in their own way.
%
% Note: If installed, RSKimages will use the perceptually uniform 
%       oceanographic colourmaps in the cmocean toolbox:
%       https://www.mathworks.com/matlabcentral/fileexchange/57773-cmocean-perceptually-uniform-colormaps
%        
%       http://dx.doi.org/10.5670/oceanog.2016.66        
%
% Inputs:
%   [Required] - RSK - Structure, with profiles as read using RSKreadprofiles.
%
%   [Optional] - channel - Longname of channel to plot, can be multiple in
%                      a cell, if no value is given it will plot all
%                      channels.
%
%                profile - Profile numbers to plot. Default is to use all
%                      available profiles.  
%
%                direction - 'up' for upcast, 'down' for downcast. Default
%                      is down.
%
%                reference - Channel that will be plotted as y. Default
%                      'Sea Pressure', can be any other channel.
%
%                showgap - Plotting with interpolated profiles onto a 
%                      regular time grid, so that gaps between each
%                      profile can be shown when set as true. Default is 
%                      false. 
%          
%                threshold - Time threshold in seconds to determine the
%                      maximum gap length shown on the plot. Any gap 
%                      smaller than the threshold will not show. 
%
%                schedule - Schedule to plot. Default is 'default'. Can be
%                      'default' or a label string. Here 'default' is the
%                      reserved generic default
%                      selector, not a literal label: it resolves to the
%                      schedule with the most non-NaN Conductivity
%                      samples, then Temperature, then schedule 1.
%
% Outputs:
%   [Optional] - handles - Image handles object created, use to set 
%                properties
%
%                axes - Axes object of the plot.
%
%                RSK - Structure, with RSK.im field containing data for 2D
%                visualisation.
%
% Example: 
%     handles = RSKimages(rsk,'direction','down'); 
%     OR
%     [handles, axes, rsk] = RSKimages(rsk,'channel',{'Temperature','Conductivity'},'direction','down','showgap',true,'threshold',600);
%
% See also: RSKbinaverage, RSKgenerate2D.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


checkDirection = @(x) ischar(x) || isempty(x);
p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'channel', 'all');
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'direction', '', checkDirection);
addParameter(p, 'reference', 'Sea Pressure', @ischar);
addParameter(p,'showgap', false, @islogical)
addParameter(p,'threshold', [], @isnumeric)
addParameter(p, 'schedule', 'default', @ischar);
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
channel = p.Results.channel;
profile = p.Results.profile;
direction = p.Results.direction;
reference = p.Results.reference;
showgap = p.Results.showgap;
threshold = p.Results.threshold;
schedule = p.Results.schedule;

isProfile = isfield(RSK.dataArrays{1},'direction');
if ~isProfile 
    RSKerror('RSK contains no profiles, use RSKreadprofiles first.');
end

checkDataField(RSK)
channels = cellchannelnames(RSK, channel);

validChannels = {};
for chIndex = 1:length(channels)
    chan = channels{chIndex};
    if ~(strcmp(chan, 'Pressure') || strcmp(chan, 'Sea Pressure') || strcmp(chan, 'Depth'))
        validChannels{end+1} = chan; %#ok<AGROW>
    end
end

if isempty(validChannels)
    RSKerror('There are only pressure, sea pressure or depth channel in the rsk file, use RSKplotdata...')
end

scheduleId = resolveimageschedule(RSK, schedule);
RSK = RSKgenerate2D(RSK, 'channel', validChannels, 'profile', profile, ...
                    'direction', direction, 'reference', reference, ...
                    'schedule', scheduleId);
RSK.im.scheduleLabel = getschedulelabel(RSK, scheduleId);

cref = getchannelindex(RSK,reference);
x = RSK.im.x;
y = RSK.im.y;
data = RSK.im.data;

clf
for k = 1:length(RSK.im.channel)
    c = RSK.im.channel(k);
    binValues = data(:,:,k);

    axes(k) = subplot(length(RSK.im.channel),1,k);
    if ~showgap
        handles(k) = pcolor(x, y, binValues);
        shading interp
        set(handles(k), 'AlphaData', isfinite(binValues)); % plot NaN values in white.
    else
        % Sometimes profiles are not continuous in time, here recreate the
        % 2D(time * depth) matrix with x of continuous time and NaN when no
        % profiles measured
        unit_time = min(abs(x(1:end-1) - x(2:end)));% select the smallest time space between two profiles as unitTime
        N = round((x(end)-x(1))/unit_time);
        x_itp = linspace(x(1), x(end), N); % rebuild x with continuous time

        ind_mt = bsxfun(@(x,y) abs(x-y), x(:), reshape(x_itp,1,[]));
        [~, ind_itp] = min(ind_mt,[],2);
        ind_nan = setxor(ind_itp, 1:length(x_itp));% get indices when no profiles measured

        binValues_itp = interp1(x,binValues',x_itp)';
        binValues_itp(:,ind_nan) = NaN;

        if ~isempty(threshold);
            diff_idx = diff(ind_itp);
            gap_idx = find(diff_idx > 1);

            remove_gap_idx = [];
            for g = 1:length(gap_idx)
                temp_idx = ind_itp(gap_idx(g))+1 : ind_itp(gap_idx(g))+1+diff_idx(gap_idx(g))-2;
                if length(temp_idx)*unit_time*86400 < threshold; % seconds
                    remove_gap_idx = [remove_gap_idx, temp_idx];
                end
            end

            binValues_itp(:,remove_gap_idx) = [];
            x_itp(remove_gap_idx) = [];

            handles(k) = pcolor(x_itp, y, binValues_itp);
            shading interp
        else
            handles(k) = imagesc(x_itp, y, binValues_itp);
        end
        set(handles(k), 'AlphaData', isfinite(binValues_itp));
    end

    setcolormap(RSK.channels(c).longName);
    cb = colorbar;
    ylabel(cb, RSK.channels(c).units)
    ylabel(sprintf('%s (%s)', RSK.channels(cref).longName, RSK.channels(cref).units));
    set(gca, 'YDir', 'reverse')
    if isempty(RSK.im.scheduleLabel)
        titlestr = sprintf('%s | %s - %s', ...
                      RSK.channels(c).longName, ...
                      datestr(RSK.im.x(1), 'mmm dd HH:MM'), ...
                      datestr(RSK.im.x(end),'mmm dd HH:MM'));
    else
        titlestr = sprintf('%s | %s | %s - %s', ...
                      RSK.channels(c).longName, ...
                      RSK.im.scheduleLabel, ...
                      datestr(RSK.im.x(1), 'mmm dd HH:MM'), ...
                      datestr(RSK.im.x(end),'mmm dd HH:MM'));
    end
    h = title(titlestr);
    set(gcf, 'Renderer', 'painters')
    set(h, 'EdgeColor', 'none');
    datetick('x')
    axis tight
end

if nargout == 0
    varargout = {};
else
    varargout{1} = handles;
    varargout{2} = axes;
    varargout{3} = RSK;
end

    function scheduleId = resolveimageschedule(RSK, scheduleSelector)
        scheduleIds = resolveschedules(RSK, scheduleSelector);
        if numel(scheduleIds) ~= 1
            error('RSKtools:invalidScheduleInput', ...
                'RSKimages can only plot one schedule at a time. Specify a single schedule label or ''default''.');
        end
        scheduleId = scheduleIds(1);
    end

    function label = getschedulelabel(RSK, scheduleId)
        % The schedule label for the plot title, or '' when there is nothing
        % meaningful to show (single-schedule file or a schedule without a
        % label). The internal numeric schedule id is never used.
        label = '';
        if RSK.scheduleNumber > 1 && isfield(RSK, 'schedules') ...
                && numel(RSK.schedules) >= scheduleId ...
                && isfield(RSK.schedules(scheduleId), 'label') ...
                && ~isempty(RSK.schedules(scheduleId).label)
            label = RSK.schedules(scheduleId).label;
        end
    end

end
