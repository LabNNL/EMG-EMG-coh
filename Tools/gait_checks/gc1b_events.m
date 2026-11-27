% GC1B_EVENTS  Gait check 1b (read-only): do the Nexus events agree with an
% independent, floor-height-free detection, and does the surface effect on
% stance, double support and stride-time variability survive it?
%
% The manually placed Nexus events stay the ground truth of the pipeline;
% this is only a check that the work done is right. Nothing here feeds back
% into the analysis.
%
% Independent detection (Zeni et al. 2008, Gait Posture 27:710): along the
% direction of progression, heel strike = maximum of (heel - pelvis), toe-off
% = minimum of (toe - pelvis). Pelvis = centroid of LASI/RASI/LPSI/RPSI;
% markers low-pass filtered at 6 Hz; extrema refined to sub-frame by a
% parabola. Participants without pelvis markers are left out.
%
%   A. Event by event: Zeni - Nexus time (ms) for each Nexus event matched to a
%      Zeni event of the same type and side within +-100 ms; per surface and
%      age group (median offset, spread, matched %). A surface-dependent offset
%      or spread would mean the events are placed differently on uneven floors.
%   B. Same strides, both methods: stance, double support (same definitions as
%      gait_extract_cycles) and stride-time CV, on the QC-ok cycles of
%      GAIT_CYCLES whose events all have a Zeni match. Surface effects
%      (Medium - Flat, High - Flat, participant means) by method, and their
%      difference.
%
% Reads   GAIT_CYCLES.mat (which cycles pass the gait QC), the C3D files, the metadata
% Writes  Results/gait_checks/gc1b_events/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
G = C.gait;
outDir = fullfile(C.paths.results_dir, 'gait_checks', 'gc1b_events');
if ~isfolder(outDir), mkdir(outDir); end
if isfile(fullfile(outDir, 'gc1b.log')), delete(fullfile(outDir, 'gc1b.log')); end
diary(fullfile(outDir, 'gc1b.log')); diary on

P.cutoff_hz = 6;
P.match_window_s = 0.10;
P.min_separation_s = 0.35;     % between two events of the same type and side
P.min_prominence_frac = 0.15;  % of the trial's range of the relative position

L = load(G.io.cycles_mat, 'GAIT_CYCLES');
GC = L.GAIT_CYCLES;
META = read_gait_metadata(G.io.metadata_csv, C);
files = unique(GC.source_file);
c3d = dir(fullfile(G.io.c3d_dir, '**', '*.c3d'));
c3dPath = containers.Map({c3d.name}, fullfile({c3d.folder}, {c3d.name}));
fileInfo = unique(GC(:, {'source_file','subject','condition','trial_id'}), 'rows');

EV = cell(numel(files), 1);   % event matches
CY = cell(numel(files), 1);   % per-cycle parameters by method
status = strings(numel(files), 1);
fprintf('C3D files: %d\n', numel(files));
for i = 1:numel(files)
    if mod(i, 200) == 1, fprintf('  %d / %d\n', i, numel(files)); end
    f = files(i);
    if ~isKey(c3dPath, char(f)), status(i) = "c3d_not_found"; continue; end
    try
        [EV{i}, CY{i}, status(i)] = one_trial(c3dPath(char(f)), C, P);
    catch ME
        status(i) = "error: " + ME.message;
    end
    info = fileInfo(fileInfo.source_file == f, :);
    if ~isempty(EV{i}), EV{i} = [repmat(info(1, :), height(EV{i}), 1), EV{i}]; end
    if ~isempty(CY{i}), CY{i} = [repmat(info(1, :), height(CY{i}), 1), CY{i}]; end
end
fprintf('\nTrial status:\n');
disp(groupsummary(table(status), 'status'));
EV = vertcat(EV{:});
CY = vertcat(CY{:});
EV = innerjoin(EV, META(:, {'subject','age_group'}), 'Keys', 'subject');
CY = innerjoin(CY, META(:, {'subject','age_group'}), 'Keys', 'subject');
writetable(EV, fullfile(outDir, 'GC1B_EVENT_MATCHES.csv'));

%% A. event by event
fprintf('\nA. Zeni - Nexus (ms), Nexus events matched within +-%.0f ms\n', 1000 * P.match_window_s);
EV.diff_ms = 1000 * (EV.t_zeni - EV.t_nexus);
EV.matched = isfinite(EV.diff_ms);
[g, SA] = findgroups(EV(:, {'event','condition'}));
SA.n_nexus_events = splitapply(@numel, EV.matched, g);
SA.pct_matched = 100 * splitapply(@mean, EV.matched, g);
SA.median_ms = splitapply(@(x) median(x, 'omitnan'), EV.diff_ms, g);
SA.p25_ms = splitapply(@(x) prctile(x(isfinite(x)), 25), EV.diff_ms, g);
SA.p75_ms = splitapply(@(x) prctile(x(isfinite(x)), 75), EV.diff_ms, g);
SA.sd_ms = splitapply(@(x) std(x, 'omitnan'), EV.diff_ms, g);
disp(SA);
SG = groupsummary(EV, {'event','age_group','condition'}, @(x) median(x, 'omitnan'), 'diff_ms');
writetable(SA, fullfile(outDir, 'GC1B_EVENT_OFFSETS_BY_SURFACE.csv'));
writetable(SG, fullfile(outDir, 'GC1B_EVENT_OFFSETS_BY_AGE_SURFACE.csv'));
disp(unstack(SG(:, {'event','age_group','condition','fun1_diff_ms'}), 'fun1_diff_ms', 'condition'));

% surface effect on the offset (participant medians): does Nexus place an
% event differently on the uneven floors, relative to Zeni?
fprintf('Offset change with surface (participant medians, mixed model offset ~ condition + (1|subject)):\n');
OT = table();
for e = ["HS","TO"]
    E = EV(EV.event == e & EV.matched, :);
    [g, S] = findgroups(E(:, {'subject','condition'}));
    S.offset = splitapply(@median, E.diff_ms, g);
    S.spread = splitapply(@(x) prctile(x, 75) - prctile(x, 25), E.diff_ms, g);
    OT = [OT; surface_contrasts(S, ["offset","spread"], e, C)]; %#ok<AGROW>
end
disp(OT);
writetable(OT, fullfile(outDir, 'GC1B_EVENT_OFFSET_SURFACE_TESTS.csv'));

%% B. same strides, both methods
ok = innerjoin(CY, GC(GC.qc_ok, {'source_file','leg','cycle_in_trial'}), 'Keys', {'source_file','leg','cycle_in_trial'});
fprintf('\nB. QC-ok cycles with Nexus events: %d; with all Zeni events matched (stance): %d, (double support): %d\n', ...
    height(ok), sum(isfinite(ok.stance_zeni)), sum(isfinite(ok.ds_zeni) & isfinite(ok.ds_nexus)));
J = innerjoin(ok, GC(:, {'source_file','leg','cycle_in_trial','stride_time_s'}), 'Keys', {'source_file','leg','cycle_in_trial'});
check = max(abs(J.stride_nexus - J.stride_time_s));
fprintf('Nexus stride time vs GAIT_CYCLES: max |diff| %.2g s\n', check);
writetable(ok, fullfile(outDir, 'GC1B_CYCLES_BOTH_METHODS.csv'));

both = ok(isfinite(ok.stance_zeni) & isfinite(ok.stance_nexus), :);
fprintf('Per cycle, Zeni - Nexus: stance %.2f points (median), IQR [%.2f %.2f]; stride time %.1f ms, IQR [%.1f %.1f]\n', ...
    median(both.stance_zeni - both.stance_nexus), prctile(both.stance_zeni - both.stance_nexus, [25 75]), ...
    1000 * median(both.stride_zeni - both.stride_nexus), 1000 * prctile(both.stride_zeni - both.stride_nexus, [25 75]));

% participant x condition means (cycles, then legs), on the same strides
vars = ["stance_nexus","stance_zeni","ds_nexus","ds_zeni"];
[g, PL] = findgroups(both(:, {'subject','condition','leg','age_group'}));
for v = vars, PL.(v) = splitapply(@(x) mean(x, 'omitnan'), both.(v), g); end
PL.cv_nexus = splitapply(@(x) cv_pct(x, G.params.min_cycles_for_cv), both.stride_nexus, g);
PL.cv_zeni  = splitapply(@(x) cv_pct(x, G.params.min_cycles_for_cv), both.stride_zeni, g);
[g, PS] = findgroups(PL(:, {'subject','condition','age_group'}));
for v = [vars, "cv_nexus", "cv_zeni"], PS.(v) = splitapply(@(x) mean(x, 'omitnan'), PL.(v), g); end
PS.stance_diff = PS.stance_zeni - PS.stance_nexus;
PS.ds_diff = PS.ds_zeni - PS.ds_nexus;
PS.cv_diff = PS.cv_zeni - PS.cv_nexus;
writetable(PS, fullfile(outDir, 'GC1B_PARTICIPANT_MEANS_BOTH_METHODS.csv'));

fprintf('Means per surface (participant x condition):\n');
disp(groupsummary(PS, 'condition', 'mean', [vars, "cv_nexus", "cv_zeni"]));
BT = surface_contrasts(PS, [vars, "cv_nexus", "cv_zeni", "stance_diff", "ds_diff", "cv_diff"], "all", C);
fprintf('Surface contrasts by method (the *_diff rows test whether the methods disagree on the surface effect):\n');
disp(BT);
writetable(BT, fullfile(outDir, 'GC1B_SURFACE_EFFECTS_BOTH_METHODS.csv'));
for v = ["stance","ds","cv"]
    x = PS.(v + "_nexus"); y = PS.(v + "_zeni"); k = isfinite(x) & isfinite(y);
    fprintf('%s: participant-level Pearson r (Nexus vs Zeni) = %.3f, n = %d\n', v, corr(x(k), y(k)), sum(k));
end

%% figures
S = C.plotting;
conds = C.plotting.condition_order;
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 9], 'Visible', 'off');
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for e = ["HS","TO"]
    ax = nexttile(tl); hold(ax, 'on');
    E = EV(EV.event == e & EV.matched, :);
    E.condition = categorical(E.condition, cellstr(conds));
    E.age_group = categorical(E.age_group, cellstr(C.plotting.age_order));
    b = boxchart(ax, E.age_group, E.diff_ms, 'GroupByColor', E.condition, 'MarkerStyle', '.', 'MarkerSize', 3);
    for c = 1:numel(b), b(c).BoxFaceColor = S.colors.(char(conds(c))); b(c).MarkerColor = b(c).BoxFaceColor; end
    ax.XTickLabel = arrayfun(@(a) char(S.labels.(char(a))), C.plotting.age_order, 'UniformOutput', false);
    yline(ax, 0, ':'); ylim(ax, [-100 100]);
    ylabel(ax, sprintf('%s: Zeni - Nexus (ms)', e)); grid(ax, 'on'); box(ax, 'off');
    if e == "HS", legend(ax, b, cellstr(conds), 'Location', 'southwest', 'Box', 'off'); end
end
title(tl, 'GC1B: independent event detection (Zeni 2008) minus the Nexus events');
exportgraphics(fig, fullfile(outDir, 'GC1B_EVENT_OFFSETS.png'), 'Resolution', 200);
close(fig);

fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 8], 'Visible', 'off');
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
lab = ["Stance (% cycle)", "Double support (% cycle)", "Stride-time CV (%)"];
pre = ["stance", "ds", "cv"];
mCol = [0.1 0.1 0.1; 0.6 0.6 0.6];
for i = 1:3
    ax = nexttile(tl); hold(ax, 'on');
    h = gobjects(2, 1);
    for m = 1:2
        v = pre(i) + ["_nexus", "_zeni"]; v = v(m);
        mu = arrayfun(@(c) mean(PS.(v)(PS.condition == c), 'omitnan'), conds);
        ci = arrayfun(@(c) ci95(PS.(v)(PS.condition == c)), conds);
        x = (1:3) + (m - 1.5) * 0.15;
        h(m) = errorbar(ax, x, mu, ci, '-o', 'Color', mCol(m, :), 'MarkerFaceColor', mCol(m, :), 'LineWidth', 1.2);
    end
    ax.XTick = 1:3; ax.XTickLabel = cellstr(conds); xlim(ax, [0.6 3.4]);
    ylabel(ax, lab(i)); grid(ax, 'on'); box(ax, 'off');
    if i == 1, legend(ax, h, {'Nexus (manual)', 'Zeni (detected)'}, 'Location', 'best', 'Box', 'off'); end
end
title(tl, 'GC1B: same strides, both event sets (participant means \pm 95% CI)');
exportgraphics(fig, fullfile(outDir, 'GC1B_SURFACE_EFFECTS_BOTH_METHODS.png'), 'Resolution', 200);
close(fig);

fprintf('\nOutputs in %s\n', outDir);
diary off

% ---------------------------------------------------------------------------

function [EV, CY, status] = one_trial(path, C, P)
    EV = table(); CY = table();
    acq = btkReadAcquisition(path);
    cleanup = onCleanup(@() btkCloseAcquisition(acq));
    ev = btkGetEvents(acq); mk = btkGetMarkers(acq);
    fs = btkGetPointFrequency(acq); ff = btkGetFirstFrame(acq);
    pel = centroid(mk, C.gait.markers.pelvis);
    if isempty(pel) || all(isnan(pel(:, 1))), status = "no_pelvis_markers"; return; end
    k = find(all(isfinite(pel(:, 1:2)), 2));
    u = pel(k(end), 1:2) - pel(k(1), 1:2); u = u / norm(u);   % direction of progression of the trial
    t2f = @(t) t * fs - ff + 1;            % event time (s) -> marker frame (fractional)
    f2t = @(f) (f + ff - 1) / fs;
    Z = struct(); N = struct();
    for leg = ["left" "right"]
        heel = rel_position(mk, C.gait.markers.(leg).heel, pel, u, fs, P);
        toe  = rel_position(mk, C.gait.markers.(leg).toe,  pel, u, fs, P);
        Z.(leg).hs = f2t(extrema(heel, 'max', fs, P));
        Z.(leg).to = f2t(extrema(toe, 'min', fs, P));
        N.(leg).hs = sort(event_times(ev, C.a_extract_raw.events.hs.([char(leg) '_candidates'])));
        N.(leg).to = sort(event_times(ev, C.a_extract_raw.events.to.([char(leg) '_candidates'])));
        % Nexus events outside the marker recording are kept (so the cycle
        % numbering matches gait_extract_cycles); they get no Zeni match.
        for e = ["hs","to"]
            tz = match(N.(leg).(e), Z.(leg).(e), P.match_window_s);
            EV = [EV; table(repmat(leg, numel(tz), 1), repmat(upper(e), numel(tz), 1), N.(leg).(e)(:), tz(:), ...
                'VariableNames', {'leg','event','t_nexus','t_zeni'})]; %#ok<AGROW>
            Z.(leg).([char(e) '_m']) = tz;   % Zeni time matched to each Nexus event (NaN if none)
        end
    end
    % per cycle, Nexus cycle k = Nexus HS k -> k+1 (as gait_extract_cycles)
    for leg = ["left" "right"]
        c = opposite_leg(leg);
        hs = N.(leg).hs; hsz = Z.(leg).hs_m;
        for k = 1:numel(hs) - 1
            [stN, dsN] = stance_ds(hs(k), hs(k+1), N.(leg).to, N.(c).hs, N.(c).to);
            [stZ, dsZ] = deal(NaN);
            if all(isfinite(hsz([k k+1])))
                % Zeni events of the same steps: the matches of the Nexus events in the cycle
                [stZ, dsZ] = stance_ds(hsz(k), hsz(k+1), Z.(leg).to_m, Z.(c).hs_m, Z.(c).to_m, ...
                    hs(k), hs(k+1), N.(leg).to, N.(c).hs, N.(c).to);
            end
            CY = [CY; table(leg, k, hs(k+1) - hs(k), hsz(k+1) - hsz(k), stN, stZ, dsN, dsZ, ...
                'VariableNames', {'leg','cycle_in_trial','stride_nexus','stride_zeni','stance_nexus','stance_zeni','ds_nexus','ds_zeni'})]; %#ok<AGROW>
        end
    end
    status = "ok";
end

function [st, ds] = stance_ds(h0, h1, ito, chs, cto, nh0, nh1, nito, nchs, ncto)
% Stance and double support (% of the cycle) as in gait_extract_cycles.
% With the extra Nexus arguments, the Zeni events used are the matches of the
% Nexus events that gait_extract_cycles uses for that cycle (same steps).
    st = NaN; ds = NaN;
    if nargin == 5
        iTO = ito(ito > h0 & ito < h1); cHS = chs(chs > h0 & chs < h1);
        if isempty(iTO), return; end
        st = 100 * (iTO(1) - h0) / (h1 - h0);
        if ~isempty(cHS)
            cTO = cto(cto > h0 & cto < cHS(1)); iA = iTO(iTO > cHS(1));
            if ~isempty(cTO) && ~isempty(iA)
                ds = 100 * ((cTO(1) - h0) + (iA(1) - cHS(1))) / (h1 - h0);
            end
        end
        return;
    end
    jTO = find(nito > nh0 & nito < nh1); jHS = find(nchs > nh0 & nchs < nh1);
    if isempty(jTO) || ~isfinite(ito(jTO(1))), return; end
    st = 100 * (ito(jTO(1)) - h0) / (h1 - h0);
    if ~isempty(jHS)
        jcTO = find(ncto > nh0 & ncto < nchs(jHS(1))); jA = jTO(nito(jTO) > nchs(jHS(1)));
        if ~isempty(jcTO) && ~isempty(jA) && all(isfinite([cto(jcTO(1)) ito(jA(1)) chs(jHS(1))]))
            ds = 100 * ((cto(jcTO(1)) - h0) + (ito(jA(1)) - chs(jHS(1)))) / (h1 - h0);
        end
    end
end

function tz = match(tn, tzAll, win)
    tz = nan(size(tn));
    for i = 1:numel(tn)
        [d, j] = min(abs(tzAll - tn(i)));
        if ~isempty(d) && d <= win, tz(i) = tzAll(j); end
    end
end

function x = rel_position(mk, candidates, pel, u, fs, P)
% (marker - pelvis) along the progression direction, gaps <= 10 frames
% filled, low-pass filtered; NaN where the marker or pelvis is missing.
    m = marker_xyz(mk, candidates);
    if isempty(m), x = nan(size(pel, 1), 1); return; end
    x = (m(:, 1:2) - pel(:, 1:2)) * u(:);
    x = fillmissing(x, 'linear', 'MaxGap', 10, 'EndValues', 'none');
    [b, a] = butter(4, P.cutoff_hz / (fs / 2));
    good = isfinite(x);
    d = diff([0; good; 0]); s = find(d == 1); e = find(d == -1) - 1;
    for k = 1:numel(s)
        if e(k) - s(k) + 1 > 12, x(s(k):e(k)) = filtfilt(b, a, x(s(k):e(k))); else, x(s(k):e(k)) = NaN; end
    end
end

function f = extrema(x, kind, fs, P)
% Frames (fractional, parabolic refinement) of the maxima or minima of x.
    if kind == "min", x = -x; end
    rng = max(x) - min(x);
    if ~isfinite(rng) || rng == 0, f = []; return; end
    pk = find(islocalmax(x, 'MinSeparation', round(P.min_separation_s * fs), ...
        'MinProminence', P.min_prominence_frac * rng));
    pk = pk(pk > 1 & pk < numel(x));
    f = zeros(size(pk));
    for i = 1:numel(pk)
        y = x(pk(i) - 1:pk(i) + 1);
        den = y(1) - 2 * y(2) + y(3);
        dlt = 0; if den ~= 0, dlt = 0.5 * (y(1) - y(3)) / den; end
        f(i) = pk(i) + max(min(dlt, 0.5), -0.5);
    end
end

function T = surface_contrasts(S, vars, label, C)
% Medium - Flat and High - Flat on participant x condition values:
% v ~ condition + (1|subject), cell-means coding, Satterthwaite DF.
    S.subject = categorical(S.subject);
    S.condition = categorical(S.condition, cellstr(C.plotting.condition_order));
    T = table();
    for v = string(vars)
        Sm = S(isfinite(S.(v)), :);
        m = fitlme(Sm, char(v + " ~ -1 + condition + (1|subject)"), 'DummyVarCoding', 'full', 'FitMethod', 'REML');
        n = string(m.CoefficientNames);
        for c = ["Medium","High"]
            Lc = double(n == "condition_" + c) - double(n == "condition_Flat");
            est = Lc * m.Coefficients.Estimate;
            [p, ~, ~, df] = coefTest(m, Lc, 0, 'DFMethod', 'satterthwaite');
            se = sqrt(Lc * m.CoefficientCovariance * Lc');
            T = [T; table(string(label), v, c + " - Flat", est, est - tinv(0.975, df) * se, est + tinv(0.975, df) * se, p, ...
                numel(unique(Sm.subject)), 'VariableNames', {'set','measure','contrast','estimate','ci_low','ci_high','p','n_subjects'})]; %#ok<AGROW>
        end
    end
end

function P = centroid(mk, names)
    X = [];
    for m = names
        xyz = marker_xyz(mk, m);
        if isempty(xyz), P = []; return; end
        X = cat(3, X, xyz);
    end
    P = mean(X, 3);
end

function xyz = marker_xyz(mk, candidates)
    xyz = [];
    f = fieldnames(mk);
    for c = string(candidates)
        k = find(strcmpi(f, c), 1);
        if ~isempty(k)
            xyz = double(mk.(f{k})); xyz(all(xyz == 0, 2), :) = NaN;
            return;
        end
    end
end

function t = event_times(ev, candidates)
    t = [];
    for c = string(candidates)
        if isfield(ev, char(c)), t = ev.(char(c)); t = t(:); return; end
    end
end

function c = cv_pct(x, minN)
    x = x(isfinite(x));
    if numel(x) < minN, c = NaN; else, c = 100 * std(x) / mean(x); end
end

function e = ci95(v)
    v = v(isfinite(v));
    e = tinv(0.975, max(numel(v) - 1, 1)) * std(v) / sqrt(numel(v));
end
