function RSK = correcttau60(RSK, varargin)

% correcttau60 - Apply SCI-22 algorithm to correct conductivity for
%                the "tau60" thermal dynamic error.
%
% Syntax:  RSK = correcttau60(RSK,'CTcoef',CTcoef,[OPTIONS])
%    
% Inputs:
%   [Required] - RSK - Structure containing logger data.
%
%                CTcoef - Conductivity-temperature coefficient for the
%                      long-term thermal dynamic correction, applied as
%                      Ccor = C ./ (1 + CTcoef*(CT - T)) (e.g. 2.4e-4).
%                      Required; no default.
%
%   [Optional] - profile - Profile number. Default is all available 
%                       profiles.
%
%                direction - 'up' for upcast, 'down' for downcast, or
%                      'both' for all. Default is all directions available.
%
%                visualize - To give a diagnostic plot on specified profile
%                      number(s). Original and processed data will be
%                      plotted to show users how the algorithm works.
%                      Default is 0.
%
%                 schedule - Schedule to work on. Can be a schedule name
%                       (string). Default is
%                       'default', the reserved generic selector which
%                       resolves to the schedule with the most non-NaN
%                       Conductivity data (then Temperature), falling back
%                       to schedule 1.
%
% Outputs:
%    RSK - Structure with corrected conductivity
%
% Example:
%    rsk = correcttau60(rsk,'CTcoef',2.4e-4)
%
% See also: RSKcorrecttau.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-06-01


validDirections = {'down', 'up', 'both'};
checkDirection = @(x) any(validatestring(x,validDirections));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'CTcoef', [], @isnumeric);
addParameter(p, 'profile', [], @isnumeric);
addParameter(p, 'direction', [], checkDirection);
addParameter(p, 'visualize', 0, @isnumeric);
addParameter(p, 'schedule', 'default', @(x) ischar(x) || isnumeric(x));
parse(p, RSK, varargin{:});

RSK = p.Results.RSK;
CTcoef = p.Results.CTcoef;
profile = p.Results.profile;
direction = p.Results.direction;
visualize = p.Results.visualize;
schedule = p.Results.schedule;
scheduleId = resolveschedule(RSK, schedule);

data = RSK.dataArrays{scheduleId};

checkDataField(RSK)

if isempty(CTcoef)
    RSKwarning('Please specify CTcoef.')
    return
end

[Tcol,CTcol,Ccol] = getchannelindex(RSK,{'Temperature','Conductivity Cell Temperature','Conductivity'});
castidx = getdataindex(RSK, profile, direction,'scheduleId',scheduleId);

if visualize ~= 0; 
    [raw, diagndx] = checkDiagPlot(RSK, visualize, direction, castidx,scheduleId); 
end

for ndx = castidx
    T =  data(ndx).values(:,Tcol);
    CT = data(ndx).values(:,CTcol);
    C =  data(ndx).values(:,Ccol);
    Ccor = C./ (1 + CTcoef* (CT - T));
    data(ndx).values(:,Ccol) = Ccor;
end

RSK.dataArrays{scheduleId} = data;

if visualize ~= 0      
    for d = diagndx;
        figure
        doDiagPlot(RSK,raw,'ndx',d,'channelidx',Ccol,'fn',mfilename,'scheduleId',scheduleId); 
    end
end 

logentry = ['Schedule ' num2str(scheduleId) ' long term dynamic correction applied to conductivity with CTcoef = ' num2str(CTcoef) '.'];
RSK = RSKappendtolog(RSK, logentry);

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end