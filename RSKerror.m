function RSKerror(errorMessage, varargin)

% RSKerror - Throw an error.
%
% Syntax:  RSKerror(errorMessage)
%          RSKerror(formatString, arg1, arg2, ...)
%
% Behaves like MATLAB's built-in error() in that additional arguments
% are passed through sprintf for printf-style formatting. Callers can
% therefore write either
%
%     RSKerror('Plain text message')
%
% or
%
%     RSKerror('Length mismatch in schedule %d, expected %d samples', sId, n)
%
% Inputs:
%    [Required] - errorMessage - Plain text or sprintf format string.
%    [Optional] - varargin     - Values substituted into the format
%                                string when present.

p = inputParser;
addRequired(p, 'errorMessage', @ischar);
parse(p, errorMessage)
errorMessage = p.Results.errorMessage;

if ~isempty(varargin)
    errorMessage = sprintf(errorMessage, varargin{:});
end

error(errorMessage)

end

