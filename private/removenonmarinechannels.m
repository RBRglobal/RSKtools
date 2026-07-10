function [RSK, isDerived] = removenonmarinechannels(RSK)

% removenonmarinechannels - Remove hidden or derived channels.
%
% Syntax:  [RSK, isDerived] = removenonmarinechannels(RSK)
%
% Removes the hidden or derived channels from the channels table and
% returns a logical index vector. They are also removed from
% instrumentChannels if the field exists. 
%
% Inputs:
%    RSK - Structure
%
% Outputs:
%    RSK - Structure with only marine channels.
%
%    isDerived - Logical index describing which channels are non-marine.
%
% See also: RSKopen, readheaderfull.
%
% Author: RBR Ltd. Ottawa ON, Canada
% email: support@rbr-global.com
% Website: www.rbr-global.com
% Last revision: 2026-03-30


p = inputParser;
addRequired(p, 'RSK', @isstruct);
parse(p, RSK)

RSK = p.Results.RSK;


isCoda = isfield(RSK,'instruments') && isfield(RSK.instruments,'model') && ~isempty(RSK.instruments) && strcmpi(RSK.instruments.model,'RBRcoda');
isBPR = isfield(RSK,'instruments') && isfield(RSK.instruments,'model') && strncmpi(RSK.instruments.model,'RBRquartz',9);

if ~strcmpi(RSK.dbInfo(end).type, 'EPdesktop') && ~isCoda && isfield(RSK,'instrumentChannels')     
    instrumentChannels = RSK.instrumentChannels;
    if isfield(instrumentChannels,'channelStatus')
        % Preserve the full (unfiltered) instrumentChannels before dropping hidden/
        % derived channels, so RSKreaddata can build the hidden/derived column mask
        % against the complete set of data-table columns. Without this, the pre-3.0.0
        % ("full"/EPdesktop) read path had no unfiltered copy and RSKreaddata masked
        % with the already-filtered list, silently dropping trailing data columns and
        % shifting every channel after a hidden one. readstandardtablesv300 also saves
        % this; guard so we never overwrite a copy already taken.
        if ~isfield(RSK, 'instrumentChannels_unfiltered')
            RSK.instrumentChannels_unfiltered = RSK.instrumentChannels;
        end
        isDerived = logical(bitget([instrumentChannels.channelStatus],3)); % Check the 4th bit (0x04)
        isHidden = logical(bitget([instrumentChannels.channelStatus],1)); % Check the 2nd bit (0x01)
        if RSK.toolSettings.readHiddenChannels || isBPR
            isRemoved = isDerived;
        else
            isRemoved = isDerived | isHidden;
        end
        % Remove from channels by matching channelID, since instrumentChannels
        % may contain entries for channels not present in the channels table.
        removedChannelIDs = [instrumentChannels(isRemoved).channelID];
        channelIDs = [RSK.channels.channelID];
        RSK.channels(ismember(channelIDs, removedChannelIDs)) = [];
        RSK.instrumentChannels(isRemoved) = [];
    end
end

end

