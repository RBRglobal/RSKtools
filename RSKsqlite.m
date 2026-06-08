function varargout = RSKsqlite(varargin)

% RSKsqlite - Wrapper to expose mksqlite for test and external use.
%
% Syntax: result = RSKsqlite(varargin)
%
% Delegates all arguments to mksqlite (in private/).
% This wrapper exists because mksqlite is in the private directory
% and can only be called by functions in the rsktools root.

[varargout{1:nargout}] = mksqlite(varargin{:});

end
