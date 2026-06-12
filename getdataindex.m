function castidx = getdataindex(RSK, varargin)

% getdataindex - Return the index of data elements requested.
%
% Syntax:  [castidx] = getdataindex(RSK, [OPTIONS])
% 
% Selects the data elements that fulfill the requirements described by the 
% profile number and direction arguments.
%
% Inputs:
%   [Required] - RSK - Structure containing the logger data
%
%   [Optional] - profile - Profile number. Default is to use all profiles
%                      available.
% 
%                direction - Cast direction. Default is to use all
%                      directions available.
%
%                scheduleId - Schedule number selecting which schedule's
%                      dataArrays to index (RSK.dataArrays{scheduleId}).
%                      Default is 1.
%
% Outputs:
%    castidx - Array containing the index of data's elements.
%
% See also: RSKplotprofile, RSKsmooth, RSKdespike.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01

checkDirection = @(x) ischar(x) || isempty(x);
validateScheduleIdScalar = @(x) isnumeric(x) && isscalar(x) ;

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addOptional(p, 'profile', [], @isnumeric);
addOptional(p, 'direction', [], checkDirection);
addParameter(p, 'scheduleId', 1, validateScheduleIdScalar);
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
profile = p.Results.profile;
direction = p.Results.direction;
scheduleId = p.Results.scheduleId;

% Retrieve the dataset for the current schedule
dataset = RSK.dataArrays{scheduleId};

% Check if dataset is a profile
isProfile = isfield(dataset, 'direction') && isfield(dataset, 'profilenumber');

if isProfile
    if isempty(direction) || strcmpi(direction, 'both')
        if isempty(profile)
            castidx = 1:length(dataset);  % Select all entries
        else
            castidx = find(ismember([dataset.profilenumber], profile));  % Find entries matching the profile
        end
    elseif strcmpi(direction, 'up') || strcmpi(direction, 'down')
        if isempty(profile)
            castidx = find(ismember({dataset.direction}, direction));  % Find entries matching the direction
        else
            castidx = find(ismember([dataset.profilenumber], profile) & ismember({dataset.direction}, direction));  % Find matching profile and direction
        end
    end
else
    castidx = 1;  % If no profile, select the first entry
end

% If no indices are found, raise an error
if isempty(castidx)
    RSKerror('The profile or direction requested does not exist in this dataset.');
end

