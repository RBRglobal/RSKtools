%% RSKtools Demo
% Welcome to the RSKtools demo. This script mirrors the
% |pyRSKtools_demo.ipynb| notebook used by the Python toolbox so users can
% follow the same flow in MATLAB. For more detailed documentation, please
% refer to <https://docs-static.rbr-global.com/rsktools/>.
%
% If you have any questions or want to request new features, contact us at
% support@rbr-global.com.
%
% Publish this script to HTML or PDF with:
%
%   publish('Demo.m', 'html')
%   publish('Demo.m', 'pdf')


%% Read the data
% To read the metadata and the actual data from an RSK file, do the
% following:

close all;                            % start with no leftover figures
rsk = RSKopen('../sample.rsk');       % open and read metadata
rsk = RSKreaddata(rsk);               % read the data table

% Inspect the channels available and the first few samples:
{rsk.channels.longName}               % channel long names
rsk.data.tstamp(1:4)                  % first 4 timestamps
rsk.data.values(1:4,:)                % first 4 rows of channel data

%%
% To read only a subset of the data (handy when the dataset is large), pass
% |t1| and |t2| in MATLAB |datenum| format:

t1 = datenum('2021-10-30 05:30:00');
t2 = datenum('2021-10-30 05:45:00');
rsk = RSKreaddata(rsk, 't1', t1, 't2', t2);
rsk.data.tstamp(1:4)
rsk.data.values(1:4,:)


%% Retrieve metadata from the RSK
% Most metadata fields are stored directly on the |RSK| struct. For
% example, to view the instrument channels:

rsk.instrumentChannels

%%
% Likewise, schedule information can be displayed with:

rsk.schedules(1)

%%
% For a list of metadata stored on the RSK struct, see the |RSK| section of
% the on-line manual.


%% Work with profiles
% To plot all profiles at once, first derive the reference channels and
% then call |RSKplotprofiles|:

rsk = RSKreaddata(rsk);                  % read all data
rsk = RSKreadprofiles(rsk);              % split data into profiles first
% RSKreadprofiles re-reads from the SQLite file, so any in-memory derived
% channels are dropped. Derive after RSKreadprofiles so the derived
% channels live on each profile's values matrix.
rsk = RSKderiveseapressure(rsk);         % sea pressure as reference axis
rsk = RSKderivedepth(rsk);               % depth as alternative reference

% Without input arguments, RSKplotprofiles plots every profile/channel:
figure; RSKplotprofiles(rsk);

%%
% To restrict to a few profiles and/or channels, pass extra arguments:

figure; RSKplotprofiles(rsk, 'channel', {'Conductivity','Temperature'}, ...
                     'profile', 1:3);

%%
% Switch the reference channel to depth and only plot upcasts:

figure; [fig, ax] = RSKplotprofiles(rsk, 'channel', {'Conductivity','Temperature'}, ...
                                 'profile', 1:3, ...
                                 'direction', 'up', ...
                                 'reference', 'Depth');


%% Compute profiles
% If a file lacks pre-recorded profile regions, |RSKfindprofiles| detects
% them from the data (requires pressure; conductivity is optional). It
% must be called *before* |RSKreadprofiles| because it expects a single
% time-series ``data.values``, not the per-profile struct array that
% |RSKreadprofiles| produces. Our sample.rsk already has profile regions,
% so we don't need it; the call would look like:
%
%   rsk = RSKfindprofiles(rsk, 'pressureThreshold', 3);   % detect
%   rsk = RSKreadprofiles(rsk);                            % then split
%
% Any pre-recorded profile regions in the file are replaced by the
% detection output. |pressureThreshold| (default 3 dbar) controls the
% pressure reversal required to trigger a new profile.


%% Plot data as a time series
% To plot data as a time series for almost any RBR instrument, use
% |RSKplotdata|. Note: |RSKreadprofiles| earlier split the data into a
% per-profile struct array; |RSKplotdata|'s |'showcast'| overlay requires
% a single time-series, so re-read the data and re-derive the channels we
% want available:

rsk = RSKreaddata(rsk);
rsk = RSKderiveseapressure(rsk);
rsk = RSKderivedepth(rsk);
rsk = RSKderivesalinity(rsk);
figure; RSKplotdata(rsk);

%%
% Restrict to specific channels and overlay cast direction with optional
% arguments:

figure; RSKplotdata(rsk, 'channel', {'Temperature','Depth'}, 'showcast', true);


%% Plot a T-S diagram
% Salinity is already derived above; call |RSKplotTS|:

figure; RSKplotTS(rsk, 'pressureThreshold', 5);   % only points with sea pressure > 5 dbar (filter surface)


%% Derive functions
% Derive functions compute quantities from measured channels. A few common
% ones are shown below; for a full list see the
% <https://docs-static.rbr-global.com/rsktools/ on-line manual>.

rsk = RSKderiveseapressure(rsk);     % sea pressure
rsk = RSKderivesalinity(rsk);        % practical salinity
rsk = RSKderivedepth(rsk);           % depth
rsk = RSKderivevelocity(rsk);        % velocity

%%
% After derivation the new channel is available for further processing and
% plotting:

salinityIndex = getchannelindex(rsk, 'Salinity');
rsk.data.values(1:10, salinityIndex)


%% Post-processing functions
% RSKtools provides a suite of post-processing methods. The full list is in
% the manual. The example below uses |RSKcalculateCTlag| to find the
% optimal C-T lag and |RSKalignchannel| to apply it.

rsk = RSKreaddata(rsk);                       % start from the raw data
rsk = RSKreadprofiles(rsk);                   % profile state for RSKplotprofiles
rsk = RSKderiveseapressure(rsk);
rsk = RSKderivesalinity(rsk);
figure; RSKplotprofiles(rsk, 'channel', 'Salinity', 'profile', 1);   % before

%%
% Compute the optimal lag and apply it:

lags = RSKcalculateCTlag(rsk);
disp(lags)

%%
rsk = RSKalignchannel(rsk, 'channel', 'Temperature', 'lag', lags);
rsk = RSKderivesalinity(rsk);                                   % re-derive
figure; RSKplotprofiles(rsk, 'channel', 'Salinity', 'profile', 1);     % after

%%
% Whether the salinity profile looks better after alignment depends on the
% dataset; post-processing should always be applied with care.


%% Export the RSK object
% RSKtools can export the processed RSK to a CSV file (essentials only) or
% to a new RSK file (more metadata preserved). Start with a fresh read of
% the file and apply the post-processing steps we want reflected in the
% exported output.

rsk = RSKopen('../sample.rsk');
rsk = RSKreaddata(rsk);
rsk = RSKreadprofiles(rsk);
rsk = RSKderiveseapressure(rsk);
rsk = RSKderivesalinity(rsk);

outdir = '../output';             % directory for exported files
if exist(outdir, 'dir')           % start clean so re-runs don't fail with
    rmdir(outdir, 's');           % "file already exists" on RSK/RSKFULL export
end
mkdir(outdir);

% CSV export — all channels and profiles:
RSK2CSV(rsk, 'outputdir', outdir);

%%
% CSV export restricted to selected channels/profiles:

RSK2CSV(rsk, 'channel', {'Temperature','Conductivity'}, ...
             'profile', 1:2, ...
             'outputdir', outdir);

%%
% RSK export. |RSK2RSK| writes an EPdesktop-format RSK file (single
% schedule only). For 3.0.0+ schema files (multi-schedule), use
% |RSK2RSKFULL| instead — see the multi-schedule section below.

RSK2RSK(rsk, 'outputdir', outdir, 'suffix', 'processed');


%% Work with a multi-schedule RSK file
% Gen3.5 and Gen4 RBR instruments can run sensors at different sampling
% rates simultaneously. Each sampling rate becomes a separate schedule in
% the 3.0.0+ schema. RSKtools handles these files; the differences are
% small but worth knowing.


%% Open and read a multi-schedule file
% Data from each schedule is stored in |rsk.dataArrays{1}|,
% |rsk.dataArrays{2}|, ... |rsk.data| is a convenience copy of
% |rsk.dataArrays{1}|.

rskm = RSKopen('../sample_multi_schedule.rsk');
rskm = RSKreaddata(rskm);

% Channel names (union of all schedules) and a few sample rows from each
% schedule:
{rskm.channels.longName}
disp('Data in schedule 1:');
rskm.dataArrays{1}.values(1:4,:)
disp('Data in schedule 2 (s.ODO):');
rskm.dataArrays{2}.values(1:4,:)


%% Schedule info
% Inspect the schedules and look up by label. Mode-specific info is
% stored on a field whose name matches the schedule mode — e.g.
% ``rskm.continuous`` for continuous schedules, ``rskm.wave`` for wave,
% etc., each a struct array indexed in the same order as
% ``rskm.schedules``.

fprintf('This RSK contains %d schedule(s).\n', rskm.scheduleNumber);
rskm.schedules(1)
rskm.continuous(1)       % first schedule's continuous-mode info

% Look up a schedule by label using its numeric index. Public RSKtools
% functions also take labels via the ``'schedules'`` / ``'schedule'``
% argument, so this raw access is rarely needed.
idxODO = find(strcmp({rskm.schedules.label}, 's.ODO'), 1);
rskm.schedules(idxODO)
rskm.continuous(idxODO)              % matching mode-info entry
rskm.dataArrays{idxODO}.values(1:4,:)

%%
% Iterate over the schedules to print a quick summary:

for i = 1:length(rskm.schedules)
    sched = rskm.schedules(i);
    nRows = length(rskm.dataArrays{i}.tstamp);
    sp = readsamplingperiod(rskm, i);
    fprintf('Schedule %d: label=''%s'', mode=%s, %d samples, period=%gs\n', ...
            i, sched.label, sched.mode, nRows, sp);
end


%% How |schedule| and |schedules| arguments work
% RSKtools functions accept either |schedules| (plural — derive/plot/export
% functions that can operate on many schedules at once) or |schedule|
% (singular — post-processing functions that operate on one at a time).
%
% |schedules| accepts: |'all'| (default for derive/plot/export), a label
% string, or a cell array of labels / numeric IDs.
%
% |schedule| accepts: |'default'| (default for post-processing — resolves
% to the schedule with most non-NaN Conductivity, then Temperature, then
% schedule 1), or a single label / numeric ID.
%
% Plot functions accept a per-channel cell array for |schedules| to mix
% sources, e.g.:
%
%   RSKplotdata(rskm, 'channel', {'Temperature','Dissolved O2'}, ...
%                     'schedules', {'s.CTD', 's.ODO'});


%% Profiles with multiple schedules
% Multi-schedule RSKs can still carry recorded profile regions. Read the
% profiles, then derive the reference channel used for plotting:

rskm = RSKfindprofiles(rskm, 'schedule', 's.CTD');   % detect using CTD pressure
rskm = RSKreadprofiles(rskm);
rskm = RSKderiveseapressure(rskm);
figure; RSKplotprofiles(rskm, 'channel', {'Temperature','Dissolved O2'}, ...
                      'profile', 1);

%%
% When manually computing profiles, pick which schedule's pressure to
% use via the |'schedule'| argument; the default chooses the schedule
% with the most non-NaN pressure data. We've already detected profiles
% above; the call would look like:
%
%   rskm = RSKfindprofiles(rskm, 'schedule', 's.CTD');   % use CTD pressure
%
% (RSKfindprofiles must be called on time-series data, before
% RSKreadprofiles splits it into profiles.)


%% Plot data time series (multi-schedule)
% |RSKplotdata| can operate on every schedule (the default) or on a
% specific subset:

rskm = RSKderivedepth(rskm);
rskm = RSKderivevelocity(rskm);

figure; RSKplotdata(rskm, 'channel', {'Temperature','Conductivity', ...
                              'Dissolved O2','Velocity'}, ...
                  'schedules', 'all');

%%
% Per-channel schedule selection (channel order matches schedules cell):
%
%   RSKplotdata(rskm, 'channel', {'Temperature','Dissolved O2'}, ...
%                     'schedules', {'s.CTD', 's.ODO'});


%% T-S plot for a specific schedule
% Plots that are inherently single-schedule take a |schedules| argument
% with one label:

rskm = RSKderivesalinity(rskm);
figure; RSKplotTS(rskm, 'schedule', 's.CTD', 'pressureThreshold', 25);   % CTD only, sea pressure > 25 dbar


%% Derive functions (multi-schedule)
% By default derive functions operate on every schedule and use the most
% recent available measurement from any schedule for each timestamp. Even
% if a schedule lacks a particular channel (e.g. the ODO schedule has no
% pressure), the derived quantity can still be filled from another
% schedule's measurements.

rskm = RSKderiveseapressure(rskm);          % all schedules
% dataArrays{i} holds the data for schedule i; index a profile and then
% a channel column.
rskm.dataArrays{idxODO}(1).values(1:4, ...
    getchannelindex(rskm, 'Sea Pressure'))

%%
% You can also target a specific schedule:

rskm = RSKreaddata(rskm);                              % reset
% RSKreaddata reset the derived columns (incl. sea pressure) to NaN on this
% v3.x file; derivedepth now requires a populated sea pressure and will not
% auto-derive an all-NaN one, so derive it again first.
rskm = RSKderiveseapressure(rskm);
rskm = RSKderivedepth(rskm, 'schedules', 's.CTD');     % only CTD
rskm = RSKderivevelocity(rskm, 'schedules', 's.CTD');
% Velocity column for the ODO schedule will be all NaN since we did not
% derive it there:
all(isnan(rskm.dataArrays{idxODO}.values(:, getchannelindex(rskm, 'Velocity'))))


%% Post-processing functions (multi-schedule)
% Post-processing functions are usually schedule-specific. They default to
% the schedule with the most non-NaN Conductivity data (then Temperature,
% then schedule 1) when |schedule| is not given. Run the same routine on
% different schedules by passing each label explicitly. Load profiles
% first so plotprofiles has the structure it needs:

rskm = RSKreadprofiles(rskm);
rskm = RSKderiveseapressure(rskm);   % reference channel for plotprofiles

figure; [fig1, ax1] = RSKplotprofiles(rskm, 'channel', {'Temperature','Dissolved O2'}, ...
                                    'direction', 'down', 'profile', 1, ...
                                    'schedules', {'s.CTD', 's.ODO'});

rskm = RSKbinaverage(rskm, 'direction', 'down', 'binSize', 20, ...
                           'boundary', 0.5, 'schedule', 's.CTD');
rskm = RSKbinaverage(rskm, 'direction', 'down', 'binSize', 50, ...
                           'boundary', 0.5, 'schedule', 's.ODO');

figure; [fig2, ax2] = RSKplotprofiles(rskm, 'channel', {'Temperature','Dissolved O2'}, ...
                                    'direction', 'down', 'profile', 1, ...
                                    'schedules', {'s.CTD', 's.ODO'});

%%
% Each |RSKbinaverage| call only changes the schedule you point it at;
% they don't interfere with each other.


%% Export to CSV or RSK (multi-schedule)
% Start fresh from the file and apply the post-processing steps we want
% reflected in the exported output.

rskm = RSKopen('../sample_multi_schedule.rsk');
rskm = RSKreaddata(rskm);
rskm = RSKfindprofiles(rskm, 'schedule', 's.CTD');
rskm = RSKreadprofiles(rskm);
rskm = RSKderiveseapressure(rskm);

outdirM = '../output';
mkdir(outdirM);

% |RSK2CSV| can still be used; with no |schedules| argument it writes one
% CSV per schedule.
RSK2CSV(rskm, 'outputdir', outdirM);
% Restrict to specific schedules:
RSK2CSV(rskm, 'outputdir', outdirM, 'schedules', {'s.CTD','s.ODO'}, ...
              'comment', 'multi-schedule demo');

%%
% To export a multi-schedule RSK back as an RSK file, use |RSK2RSKFULL|
% (EPdesktop RSK does not support multiple schedules):

RSK2RSKFULL(rskm, '../sample_multi_schedule.rsk', ...
                  'outputdir', outdirM, 'suffix', 'v300');


%% About this document
% This document was created using
% <https://www.mathworks.com/help/matlab/matlab_prog/marking-up-matlab-comments-for-publishing.html
% Matlab(TM) Markup Publishing>. To publish it as an HTML page, run:
%
%   publish('Demo.m', 'html')
%
% See |help publish| for more export options.
