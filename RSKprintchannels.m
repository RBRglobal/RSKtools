function RSKprintchannels(RSK)

% RSKprintchannels - Display instrument information, channel names,
% and units in the RSK structure
%
% Syntax:  RSKprintchannels(RSK)
%
% Inputs:
%    [Required] - RSK - Input RSK structure
%
% Outputs:
%    Printed to the MATLAB command window: the instrument model, serial ID,
%    and sampling period, followed by a table of the channel index, name, and
%    unit (with a plain-text unit column when available).
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-04-09


if isfield(RSK,'instruments') && isfield(RSK.instruments,'serialID') && ...
   isfield(RSK.instruments,'model')

    fprintf('Model: %s\n',RSK.instruments.model);
    fprintf('Serial ID: %d\n',RSK.instruments.serialID);
    try
        [fastPeriod,slowPeriod] = readsamplingperiod(RSK);
        fprintf('Sampling period: fast %0.4f second, slow %0.4f second\n',fastPeriod,slowPeriod);
    catch
        fprintf('Sampling period: %0.3f second\n',readsamplingperiod(RSK));
    end
    
end

channelTable = struct2table(RSK.channels);

% Select display columns by name
displayCols = {'longName', 'units'};
if ismember('unitsPlainText', channelTable.Properties.VariableNames)
    displayCols{end+1} = 'unitsPlainText';
end
channelTable = channelTable(:, displayCols);

% add index for RSK.data.values
channelTable.index = (1:1:height(channelTable))';

% change names
varNames = [{'channel','unit'}, repmat({'plain text unit'}, 1, length(displayCols)-2), {'index'}];
channelTable.Properties.VariableNames = varNames;

% re-order: index first, then channel, then unit
channelTable = channelTable(:,[end 1 2]);

% print to screen
disp(channelTable)


end
