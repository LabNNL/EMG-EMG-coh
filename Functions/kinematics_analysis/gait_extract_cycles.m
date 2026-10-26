function GAIT_CYCLES = gait_extract_cycles(varargin)
% GAIT_EXTRACT_CYCLES  Gait parameters of every heel-strike-to-heel-strike
% cycle, read from the C3D files that stage a used.
%
% Reads   mat_raw_EMG_data/<subject>_RAW_CYCLES_CONCAT.mat   (stage a: which trials, RAW_MARKERS.source_file)
%         the C3D files under C.gait.io.c3d_dir               (markers and events)
% Writes  mat_gait_data/GAIT_CYCLES.mat                       (GAIT_CYCLES, one row per subject x condition x leg x cycle;
%                                                              GAIT_TRIAL_LOG, one row per trial)
% Settings  C.gait (config/config_emg.m)
%
% gait_extract_cycles('Only', ["CTL_41_Medium_08.c3d"]) processes only those
% files and returns the table without saving (for checks).
%
% Heel strikes are converted to EMG samples exactly as stage a does
% (get_event_indices), so hs_sample equals stage a's orig_start and the
% cycles kept for coherence can be matched to these rows. Durations come
% from those samples (0.5 ms); positions from the marker frame of each event.
%
% Per cycle (ipsilateral heel strike HS1 -> next HS2, contralateral heel
% strike cHS and toe-offs in between):
%   speed_pelvis_mps   horizontal displacement of the LASI/RASI/LPSI/RPSI centroid / stride time
%   speed_heel_mps     horizontal heel displacement / stride time (cross-check)
%   speed_mps          speed_pelvis_mps, or speed_heel_mps when the pelvis markers
%                      are missing (speed_source says which; some participants
%                      were recorded without pelvis markers)
%   stride_length_m    heel displacement along the progression direction
%                      (the direction of the pelvis displacement over the cycle,
%                      or of the heel displacement without pelvis markers)
%   step_length_*_m    along the progression direction, between each heel at
%                      its own heel strike; the two steps add up to the stride
%   step_width_m       perpendicular to it, mean of the two steps
%   stance_pct, double_support_pct   from the toe-off events
%   mfc_m              minimum toe height in mid-swing minus the median toe
%                      height in the preceding stance (meaningful on flat floor only)

    opt = inputParser;
    opt.addParameter('Only', strings(0));
    opt.parse(varargin{:});
    only = string(opt.Results.Only);

    C = config_emg();
    G = C.gait;

    trials = list_stage_a_trials(G.io.raw_cycles_dir);
    if ~isempty(only)
        trials = trials(ismember(trials.source_file, only), :);
    end
    c3dIndex = index_c3d_files(G.io.c3d_dir);
    fprintf('Trials used by stage a: %d | C3D files found: %d\n', height(trials), c3dIndex.Count);

    rows = cell(height(trials), 1);
    logRows = cell(height(trials), 1);
    for it = 1:height(trials)
        tr = trials(it, :);
        if mod(it, 100) == 1
            fprintf('  %d / %d  %s\n', it, height(trials), tr.source_file);
        end
        if ~isKey(c3dIndex, char(tr.source_file))
            logRows{it} = {tr.subject, tr.condition, tr.trial_id, tr.source_file, "c3d_not_found", 0};
            continue;
        end
        try
            T = cycles_of_trial(c3dIndex(char(tr.source_file)), tr, C);
            rows{it} = T;
            logRows{it} = {tr.subject, tr.condition, tr.trial_id, tr.source_file, "ok", height(T)};
        catch ME
            logRows{it} = {tr.subject, tr.condition, tr.trial_id, tr.source_file, "error: " + string(ME.message), 0};
        end
    end

    GAIT_CYCLES = vertcat(rows{~cellfun(@isempty, rows)});
    GAIT_TRIAL_LOG = cell2table(vertcat(logRows{:}), 'VariableNames', ...
        {'subject','condition','trial_id','source_file','status','n_cycles'});
    if ~isempty(only)
        disp(GAIT_TRIAL_LOG);
        return;
    end

    outDir = fileparts(G.io.cycles_mat);
    if ~isfolder(outDir), mkdir(outDir); end
    save(G.io.cycles_mat, 'GAIT_CYCLES', 'GAIT_TRIAL_LOG', '-v7.3');

    fprintf('\nCycles: %d (%d pass QC) from %d trials | trials not ok: %d\n', height(GAIT_CYCLES), ...
        sum(GAIT_CYCLES.qc_ok), height(GAIT_TRIAL_LOG), sum(GAIT_TRIAL_LOG.status ~= "ok"));
    disp(groupsummary(GAIT_CYCLES(~GAIT_CYCLES.qc_ok, :), 'qc_reason'));
    fprintf('Saved %s\n', G.io.cycles_mat);
end

% ---------------------------------------------------------------------------

function trials = list_stage_a_trials(rawDir)
% One row per subject x condition x trial that stage a stored markers for.
    F = dir(fullfile(rawDir, '*_RAW_CYCLES_CONCAT.mat'));
    rows = {};
    for k = 1:numel(F)
        R = load(fullfile(F(k).folder, F(k).name), 'RAW_MARKERS');
        for subj = string(fieldnames(R.RAW_MARKERS))'
            for cond = string(fieldnames(R.RAW_MARKERS.(subj)))'
                S = R.RAW_MARKERS.(subj).(cond);
                for leg = intersect(string(fieldnames(S))', ["left" "right"])
                    for tf = string(fieldnames(S.(leg)))'
                        rows(end+1, :) = {subj, cond, erase(tf, "trial_"), string(S.(leg).(tf).source_file)}; %#ok<AGROW>
                    end
                end
            end
        end
    end
    trials = unique(cell2table(rows, 'VariableNames', {'subject','condition','trial_id','source_file'}), 'rows');
end

function M = index_c3d_files(c3dDir)
    F = dir(fullfile(c3dDir, '**', '*.c3d'));
    M = containers.Map('KeyType', 'char', 'ValueType', 'char');
    for k = 1:numel(F)
        M(F(k).name) = fullfile(F(k).folder, F(k).name);
    end
end

function T = cycles_of_trial(c3dPath, tr, C)
    G = C.gait;
    acq = btkReadAcquisition(c3dPath);
    cleanup = onCleanup(@() btkCloseAcquisition(acq));
    markers = btkGetMarkers(acq);
    fsM = btkGetPointFrequency(acq);
    fsA = btkGetAnalogFrequency(acq);
    nA  = btkGetAnalogFrameNumber(acq);
    nM  = btkGetPointFrameNumber(acq);
    dummy = zeros(nA, 1);   % get_event_indices only uses its length

    pelvis = pelvis_centroid(markers, G.markers.pelvis);
    E = struct();
    for leg = ["left" "right"]
        ev = C.a_extract_raw.events;
        E.(leg).hs = sort(get_event_indices(acq, fsA, C.general.fs_vicon, dummy, ev.hs.([char(leg) '_candidates'])));
        E.(leg).to = sort(get_event_indices(acq, fsA, C.general.fs_vicon, dummy, ev.to.([char(leg) '_candidates'])));
        E.(leg).heel = marker_xyz(markers, G.markers.(leg).heel);
        E.(leg).toe  = marker_xyz(markers, G.markers.(leg).toe);
    end

    rows = {};
    for leg = ["left" "right"]
        contra = opposite_leg(leg);
        hs = E.(leg).hs(:);
        for k = 1:numel(hs) - 1
            r = cycle_parameters(hs(k), hs(k+1), E.(leg), E.(contra), pelvis, fsA, fsM, nA, nM, G);
            rows(end+1, :) = [{tr.subject, tr.condition, leg, tr.trial_id, tr.source_file, k, ...
                hs(k), hs(k+1), fsA}, struct2cell(r)']; %#ok<AGROW>
        end
    end
    names = [{'subject','condition','leg','trial_id','source_file','cycle_in_trial', ...
        'hs_sample','next_hs_sample','fs_analog'}, fieldnames(empty_cycle())'];
    if isempty(rows)
        T = cell2table(cell(0, numel(names)), 'VariableNames', names);
    else
        T = cell2table(rows, 'VariableNames', names);
    end
end

function r = empty_cycle()
    r = struct('contra_hs_sample', NaN, 'stride_time_s', NaN, 'cadence_spm', NaN, ...
        'speed_mps', NaN, 'speed_source', "", 'speed_pelvis_mps', NaN, 'speed_heel_mps', NaN, 'stride_length_m', NaN, ...
        'step_length_contra_m', NaN, 'step_length_ipsi_m', NaN, 'step_width_m', NaN, ...
        'stance_pct', NaN, 'double_support_pct', NaN, 'mfc_m', NaN, ...
        'prog_dir_x', NaN, 'prog_dir_y', NaN, 'qc_ok', false, 'qc_reason', "");
end

function r = cycle_parameters(i0, i1, Ei, Ec, pelvis, fsA, fsM, nA, nM, G)
% i0, i1: ipsilateral heel strikes (EMG samples). Ei, Ec: events and heel/toe
% markers of the ipsilateral and contralateral leg.
    r = empty_cycle();
    toM = @(x) x / unit_scale(G.params.marker_units);   % marker units -> m
    frame = @(s) min(analog_sample_to_marker_frame(s, fsA, fsM), nM);

    r.stride_time_s = (i1 - i0) / fsA;
    r.cadence_spm = 120 / r.stride_time_s;   % two steps per stride
    f0 = frame(i0); f1 = frame(i1);

    cHS = Ec.hs(Ec.hs > i0 & Ec.hs < i1);
    iTO = Ei.to(Ei.to > i0 & Ei.to < i1);
    if ~isempty(cHS), r.contra_hs_sample = cHS(1); end

    % progression direction and speeds
    dP = [NaN NaN];
    if ~isempty(pelvis), dP = pelvis(f1, 1:2) - pelvis(f0, 1:2); end
    Hi = Ei.heel; Hc = Ec.heel;
    dH = [NaN NaN];
    if ~isempty(Hi), dH = Hi(f1, 1:2) - Hi(f0, 1:2); end
    if all(isfinite(dH)) && norm(dH) > 0
        r.speed_heel_mps = toM(norm(dH)) / r.stride_time_s;
    end
    if all(isfinite(dP)) && norm(dP) > 0
        u = dP / norm(dP);
        r.speed_pelvis_mps = toM(norm(dP)) / r.stride_time_s;
        r.speed_mps = r.speed_pelvis_mps; r.speed_source = "pelvis";
    elseif isfinite(r.speed_heel_mps)
        u = dH / norm(dH);
        r.speed_mps = r.speed_heel_mps; r.speed_source = "heel";
    else
        u = [NaN NaN];
    end
    r.prog_dir_x = u(1); r.prog_dir_y = u(2);
    n = [-u(2) u(1)];   % mediolateral axis

    if all(isfinite(dH))
        r.stride_length_m = toM(dot(dH, u));
        if ~isempty(Hc) && ~isempty(cHS)
            fc = frame(cHS(1));
            a = Hc(fc, 1:2) - Hi(f0, 1:2);   % step ending with the contralateral heel strike
            b = Hi(f1, 1:2) - Hc(fc, 1:2);   % step ending with the next ipsilateral heel strike
            r.step_length_contra_m = toM(dot(a, u));
            r.step_length_ipsi_m   = toM(dot(b, u));
            r.step_width_m = toM(mean([abs(dot(a, n)) abs(dot(b, n))]));
        end
    end

    % stance and double support
    if ~isempty(iTO)
        r.stance_pct = 100 * (iTO(1) - i0) / (i1 - i0);
        if ~isempty(cHS)
            cTO = Ec.to(Ec.to > i0 & Ec.to < cHS(1));
            iTOafter = iTO(iTO > cHS(1));
            if ~isempty(cTO) && ~isempty(iTOafter)
                r.double_support_pct = 100 * ((cTO(1) - i0) + (iTOafter(1) - cHS(1))) / (i1 - i0);
            end
        end
    end

    % minimum foot clearance: toe height between the first and last swing peaks
    if ~isempty(Ei.toe) && ~isempty(iTO)
        fTO = frame(iTO(1));
        z = Ei.toe(fTO:f1, 3);
        zStance = Ei.toe(f0:fTO, 3);
        pk = find(islocalmax(z));
        if numel(pk) >= 2 && any(isfinite(zStance))
            r.mfc_m = toM(min(z(pk(1):pk(end))) - median(zStance, 'omitnan'));
        end
    end

    [r.qc_ok, r.qc_reason] = cycle_qc(r, i1 <= nA, G.params);
end

function [ok, reason] = cycle_qc(r, inRange, P)
    reason = "";
    if ~inRange
        reason = "event_outside_recording";
    elseif isnan(r.stride_length_m) || isnan(r.speed_mps)
        reason = "heel_marker_missing";
    elseif r.stride_time_s < P.stride_time_range_s(1) || r.stride_time_s > P.stride_time_range_s(2)
        reason = "stride_time_out_of_range";
    elseif r.speed_mps < P.speed_range_mps(1) || r.speed_mps > P.speed_range_mps(2)
        reason = "speed_out_of_range";
    elseif r.speed_source == "pelvis" && abs(r.speed_heel_mps - r.speed_pelvis_mps) / r.speed_pelvis_mps > P.max_pelvis_heel_speed_diff
        reason = "pelvis_heel_speed_mismatch";
    end
    ok = reason == "";
end

function P = pelvis_centroid(markers, names)
% Mean of the pelvis markers; NaN in frames where any of them is missing.
    X = [];
    for m = names
        xyz = marker_xyz(markers, m);
        if isempty(xyz), P = nan(0, 3); return; end
        X = cat(3, X, xyz);
    end
    P = mean(X, 3);   % NaN propagates
end

function xyz = marker_xyz(markers, candidates)
% First candidate found; BTK marks gaps with (0,0,0), returned as NaN.
    xyz = [];
    f = fieldnames(markers);
    for c = string(candidates)
        k = find(strcmpi(f, c), 1);
        if ~isempty(k)
            xyz = double(markers.(f{k}));
            xyz(all(xyz == 0, 2), :) = NaN;
            return;
        end
    end
end

function s = unit_scale(units)
    switch lower(string(units))
        case "mm", s = 1000;
        case "cm", s = 100;
        otherwise, s = 1;
    end
end
