function RSK = RSKcorrectA0A(RSK)

% RSKcorrectA0A - Apply A0A correction to minimize drift in BPR
%                 pressure measurements.
%
% Syntax:  [RSK] = RSKsmooth(RSK)
%
% Offset corrections for the AzeroA are applied in post-processing to
% compensate for the drift of the pressure sensor. The drift, or offset,
% is evaluated by having a valve switch from marine pressure to the
% known "atmospheric pressure" within the instrument. Periodically, the
% valve switches from its marine phase, here it measures marine
% pressure, to its atmospheric phase, where it measures pressure within
% the instrument. The duration and interval at which is measures
% atmospheric pressures are configurable from the UI in
% Ruskin. Comparing the pressure readings with the known atmospheric
% pressure reference provides an estimate of the offset of the pressure
% sensor. In order to correct for this drift in post-processing, three
% steps are taken:
% 
% 1. The difference between the reference pressure and the measured
%    pressure (i.e., the "offset") is averaged over the last 30 s of the
%    atmospheric phase. All other readings are disregardedto ensure the
%    pressure sensor reached equilibrium with its new environment.
% 
% 2. Identically, the offset is measured during the next atmospheric 
%    phase as well.
% 
% 3. A first-order interpolation of the offset is computed in between those
%    two atmospheric phases and applied to the pressure measurement in
%    Ruskin during post-processing (see diagram below)
% 
% Inputs:
%    [Required] - RSK - Structure containing the uncorrected pressure data.
%
%
% Outputs:
%    RSK - Structure with new channels containing the correct pressures.%
%
%
% Example:
%    rsk = RSKopen('BPR_AOA_file.rsk');
%    rsk = RSKreaddata(rsk);
%    rsk = RSKderiveBPR(rsk);
%    rsk = RSKcorrectA0A(rsk);
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2020-06-03


p = inputParser;
addRequired(p, 'RSK', @isstruct);


parse(p, RSK, varargin{:})

RSK = p.Results.RSK;



end
