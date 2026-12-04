function RSK = RSKderiveO2(RSK, varargin)

% RSKderiveO2 - Derives dissolved oxygen concentration or saturation.
%
% Syntax: [RSK] = RSKderiveO2(RSK,[OPTIONS])
%
% The function derives dissolved O2 concentration from measured dissolved
% O2 saturation using R.F. Weiss (1970), or conversely, derives dissolved
% O2 saturation from measured dissolved O2 concentration using Garcia and
% Gordon (1992).  The new oxygen variable is stored in a new column in the
% data table.
%
% Salinity dependency: this function requires a populated Salinity channel.
% Salinity is never auto-derived, so if the Salinity channel is absent or
% entirely NaN, an error is raised. Derive it first with RSKderivesalinity
% (which itself needs conductivity and temperature). On v3.x files, where
% derived columns are pre-created as all-NaN, derive in dependency order:
% RSKderiveseapressure -> RSKderivesalinity -> RSKderiveO2 (sea pressure is
% needed transitively for salinity; RSKderiveO2 itself does not use or
% derive sea pressure).
%
% References:
% R.F. Weiss, The solubility of nitrogen, oxygen and argon in water and
% seawater, Deep-Sea Res., 17 (1970), pp. 721-735
%
% H.E. Garcia, L.I. Gordon, Oxygen solubility in seawater: Better fitting
% equations, Limnol. Oceanogr., 37 (6) (1992), pp. 1307-1312
%
% Inputs:
%    [Required] - RSK - Structure containing measured O2 saturation or
%                       concentration.
%
%    [Optional] - toDerive - O2 variable to derive, should only be
%                       'saturation' or 'concentration', default is
%                       'concentration'.
%
%               -  unit - Unit of derived O2 concentration. Valid inputs
%                       include umol/l, ml/l and mg/l. Default is umol/l.
%                       Only effective when toDerive is concentration.
%                       The concentration channel has one unit for all
%                       schedules, so changing its unit while schedules
%                       not selected still hold concentration values is
%                       an error; derive for all schedules instead.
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
%    RSK - Structure containing derived O2 concentration or saturation.
%
% Example:
%    rsk = RSKderiveO2(rsk, 'toDerive', 'concentration', 'unit', 'ml/l')
%
% See also: deriveO2concentration, deriveO2saturation.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-12-04


validToDerive = {'concentration','saturation'};
checkToDerive = @(x) any(validatestring(x,validToDerive));

validUnits = {'umol/l', 'umol/L','ml/l','ml/L','mg/l','mg/L'};
checkUnit = @(x) any(validatestring(x,validUnits));

p = inputParser;
addRequired(p, 'RSK', @isstruct);
addParameter(p, 'toDerive', 'concentration', checkToDerive);
addParameter(p, 'unit', 'umol/l', checkUnit);
addParameter(p, 'schedules', 'all', @(x) ischar(x) || iscell(x));
parse(p, RSK, varargin{:})

RSK = p.Results.RSK;
toDerive = lower(p.Results.toDerive);
unit = lower(p.Results.unit);
schedules = p.Results.schedules;


checkDataField(RSK)

if strcmp(toDerive,'concentration')
    RSK = deriveO2concentration(RSK,'unit',unit,'schedules',schedules);
else
    RSK = deriveO2saturation(RSK,'schedules',schedules);
end

% Option D: sync RSK.data snapshot at public function exit
RSK.data = RSK.dataArrays{1};

end
