function channelIndices = casttovector(varargin)
    % Combines multiple input arguments into a single vector.
    % Input: Any number of scalar or vector inputs
    % Output: A single vector containing all input elements
    
    % Concatenate all input arguments into a single vector
    channelIndices = [varargin{:}];
end