% GC1_PLAUSIBILITY  Gait check 1 (read-only): are the per-cycle gait
% parameters plausible, and are the cycles steady-state walking?
%
%   A. Distributions per age group x surface (stance, double support, cadence,
%      speed, stride length, step width), raw and size-normalised.
%   B. Internal consistency and implausible values:
%        - double support vs 2*stance - 100 (equal for a symmetric gait);
%        - left vs right stance in the same participant x condition;
%        - fixed plausibility ranges and within-leg robust outliers (> 5 MAD).
%   C. Position of the cycle in its trial: are the first and last cycles of a
%      trial slower or faster than the middle ones (gait initiation /
%      termination)? Share of the stride-time variance that lies between
%      trials (it enters the pooled CVs of gait_participant_tables).
%   D. Independent recomputation of stride time, stance and pelvis speed
%      for two C3D files (a young child and an adult), from the BTK event
%      times in seconds rather than from the EMG-sample indices.
%
% Reads   mat_gait_data/GAIT_CYCLES.mat (gait_extract_cycles), the metadata,
%         two C3D files (part D)
% Writes  Results/gait_checks/gc1_plausibility/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
G = C.gait;
outDir = fullfile(C.paths.results_dir, 'gait_checks', 'gc1_plausibility');
if ~isfolder(outDir), mkdir(outDir); end
if isfile(fullfile(outDir, 'gc1.log')), delete(fullfile(outDir, 'gc1.log')); end
diary(fullfile(outDir, 'gc1.log')); diary on

L = load(G.io.cycles_mat, 'GAIT_CYCLES', 'GAIT_TRIAL_LOG');
GC = L.GAIT_CYCLES;
META = read_gait_metadata(G.io.metadata_csv, C);
GC = innerjoin(GC, META(:, {'subject','age_years','age_group','L0_m'}), 'Keys', 'subject');
GC.speed_dimless = GC.speed_mps ./ sqrt(G.params.g .* GC.L0_m);
GC.cadence_dimless = GC.cadence_spm / 60 .* sqrt(GC.L0_m ./ G.params.g);   % step frequency x sqrt(L0/g)
GC.stride_length_norm = GC.stride_length_m ./ GC.L0_m;
GC.step_width_norm = GC.step_width_m ./ GC.L0_m;
GC.age_group = categorical(GC.age_group, cellstr(C.plotting.age_order));
GC.condition = categorical(GC.condition, cellstr(C.plotting.condition_order));

fprintf('GAIT_CYCLES: %d cycles, %d pass QC, %d participants, %d trials (%d not ok)\n', ...
    height(GC), sum(GC.qc_ok), numel(unique(GC.subject)), height(L.GAIT_TRIAL_LOG), sum(L.GAIT_TRIAL_LOG.status ~= "ok"));
bad = L.GAIT_TRIAL_LOG(L.GAIT_TRIAL_LOG.status ~= "ok", :);
if ~isempty(bad), disp(bad); end
OK = GC(GC.qc_ok, :);

%% A. distributions
vars = ["stance_pct","double_support_pct","cadence_spm","cadence_dimless","speed_mps","speed_dimless", ...
    "stride_length_norm","step_width_m","step_width_norm","stride_time_s"];
rows = {};
[g, K] = findgroups(OK(:, {'age_group','condition'}));
for v = vars
    for k = 1:height(K)
        x = OK.(v)(g == k);
        xf = x(isfinite(x));
        rows(end+1, :) = {string(K.age_group(k)), string(K.condition(k)), v, numel(x), ...
            numel(unique(OK.subject(g == k))), 100 * mean(~isfinite(x)), median(xf), ...
            prctile(xf, 5), prctile(xf, 95), min(xf), max(xf)}; %#ok<SAGROW>
    end
end
DIST = cell2table(rows, 'VariableNames', {'age_group','condition','parameter','n_cycles','n_subjects', ...
    'pct_missing','median','p05','p95','min','max'});
writetable(DIST, fullfile(outDir, 'GC1_DISTRIBUTIONS.csv'));
fprintf('\nA. Medians per age group x surface (QC-ok cycles):\n');
disp(unstack(DIST(:, {'age_group','condition','parameter','median'}), 'median', 'parameter'));
fprintf('Double support missing (%% of QC-ok cycles) by surface:\n');
disp(groupsummary(OK, 'condition', @(x) 100 * mean(~isfinite(x)), 'double_support_pct'));

%% B. consistency and implausible values
fprintf('\nB. Consistency\n');
r = OK.double_support_pct - (2 * OK.stance_pct - 100);
fprintf('Double support - (2*stance - 100): median %.2f, IQR [%.2f %.2f], 1-99%% [%.2f %.2f] points\n', ...
    median(r, 'omitnan'), prctile(r, 25), prctile(r, 75), prctile(r, 1), prctile(r, 99));
sumStep = OK.step_length_contra_m + OK.step_length_ipsi_m - OK.stride_length_m;
fprintf('Step lengths - stride: max |diff| %.2g m\n', max(abs(sumStep), [], 'omitnan'));

% left vs right stance, per participant x condition
[g, LR] = findgroups(OK(:, {'subject','condition','leg'}));
LR.stance = splitapply(@(x) median(x, 'omitnan'), OK.stance_pct, g);
W = unstack(LR, 'stance', 'leg');
W.diff = W.left - W.right;
fprintf('Left - right median stance: median %.2f, max |diff| %.1f points (%s %s)\n', ...
    median(W.diff, 'omitnan'), max(abs(W.diff)), W.subject(find(abs(W.diff) == max(abs(W.diff)), 1)), ...
    string(W.condition(find(abs(W.diff) == max(abs(W.diff)), 1))));
fprintf('Participant x condition with |left - right stance| > 5 points: %d of %d\n', ...
    sum(abs(W.diff) > 5), sum(isfinite(W.diff)));
writetable(W, fullfile(outDir, 'GC1_STANCE_LEFT_RIGHT.csv'));

% fixed plausibility ranges
ranges = struct('stance_pct', [50 75], 'double_support_pct', [5 45], 'cadence_spm', [60 220], ...
    'stride_length_norm', [0.6 2.2], 'step_width_m', [0 0.35], 'speed_dimless', [0.15 0.8]);
flagRows = {};
for v = string(fieldnames(ranges))'
    lim = ranges.(v);
    idx = find(OK.(v) < lim(1) | OK.(v) > lim(2));
    for i = idx'
        flagRows(end+1, :) = {"range", v, OK.subject(i), string(OK.age_group(i)), string(OK.condition(i)), OK.leg(i), ...
            OK.source_file(i), OK.cycle_in_trial(i), OK.(v)(i)}; %#ok<SAGROW>
    end
end
% within-leg robust outliers
[g, ~] = findgroups(OK(:, {'subject','condition','leg'}));
for v = ["stride_time_s","speed_dimless","stance_pct","stride_length_norm","step_width_m"]
    x = OK.(v);
    med = splitapply(@(y) median(y, 'omitnan'), x, g);
    mad1 = splitapply(@(y) 1.4826 * median(abs(y - median(y, 'omitnan')), 'omitnan'), x, g);
    z = (x - med(g)) ./ mad1(g);
    for i = find(abs(z) > 5)'
        flagRows(end+1, :) = {"within_leg_5MAD", v, OK.subject(i), string(OK.age_group(i)), string(OK.condition(i)), OK.leg(i), ...
            OK.source_file(i), OK.cycle_in_trial(i), OK.(v)(i)}; %#ok<SAGROW>
    end
end
FLAGS = cell2table(flagRows, 'VariableNames', {'rule','parameter','subject','age_group','condition','leg', ...
    'source_file','cycle_in_trial','value'});
writetable(FLAGS, fullfile(outDir, 'GC1_FLAGGED_CYCLES.csv'));
fprintf('Flagged QC-ok cycles (%d of %d unique cycles):\n', ...
    height(unique(FLAGS(:, {'source_file','leg','cycle_in_trial'}))), height(OK));
disp(groupsummary(FLAGS, {'rule','parameter','condition'}));
fprintf('Participants with most flags:\n');
FS = groupsummary(FLAGS, {'subject','age_group'}); FS = sortrows(FS, 'GroupCount', 'descend');
disp(FS(1:min(10, height(FS)), :));

%% C. position in trial
fprintf('\nC. Position of the cycle in its trial\n');
[gt, TL] = findgroups(GC(:, {'source_file','leg'}));
TL.n = splitapply(@max, GC.cycle_in_trial, gt);
GC.n_in_trial = TL.n(gt);
fprintf('Cycles per trial and leg (all cycles): median %d, range %d-%d\n', median(TL.n), min(TL.n), max(TL.n));
TLc = innerjoin(TL, unique(GC(:, {'source_file','condition','age_group'})), 'Keys', 'source_file');
disp(groupsummary(TLc, {'age_group','condition'}, {'median','min','max'}, 'n'));

OK = GC(GC.qc_ok, :);
OK.pos = repmat("middle", height(OK), 1);
OK.pos(OK.cycle_in_trial == 1) = "first";
OK.pos(OK.cycle_in_trial == OK.n_in_trial) = "last";
sel = OK.n_in_trial >= 3;
P = OK(sel, :);
[gt, ~] = findgroups(P(:, {'source_file','leg'}));
for v = ["speed_dimless","stride_time_s","stance_pct"]
    midMed = splitapply(@(x, p) median(x(p == "middle"), 'omitnan'), P.(v), P.pos, gt);
    P.(v + "_ratio") = P.(v) ./ midMed(gt);
end
POS = groupsummary(P, {'condition','pos'}, {'median', @(x) prctile(x, 25), @(x) prctile(x, 75)}, ...
    {'speed_dimless_ratio','stride_time_s_ratio','stance_pct_ratio'});
writetable(POS, fullfile(outDir, 'GC1_POSITION_IN_TRIAL.csv'));
fprintf('Ratio to the median of the middle cycles of the same trial and leg (trials with >= 3 cycles):\n');
disp(POS(:, {'condition','pos','GroupCount','median_speed_dimless_ratio','median_stride_time_s_ratio','median_stance_pct_ratio'}));
for p = ["first","last"]
    x = P.speed_dimless_ratio(P.pos == p);
    fprintf('Speed %s/middle: median %.3f, signrank p = %.2g, %.0f%% of cycles more than 5%% off\n', ...
        p, median(x, 'omitnan'), signrank(x - 1), 100 * mean(abs(x - 1) > 0.05, 'omitnan'));
end

% stride-time variance between trials (subject x condition x leg with >= 2 trials, >= 5 cycles)
[g, V] = findgroups(OK(:, {'subject','condition','leg'}));
V.n_trials = splitapply(@(t) numel(unique(t)), OK.trial_id, g);
V.n = splitapply(@numel, OK.stride_time_s, g);
V.between_share = splitapply(@between_trial_share, OK.stride_time_s, OK.trial_id, g);
V.cv_pooled = splitapply(@(x) 100 * std(x) / mean(x), OK.stride_time_s, g);
V.cv_within = splitapply(@within_trial_cv, OK.stride_time_s, OK.trial_id, g);
V = V(V.n_trials >= 2 & V.n >= G.params.min_cycles_for_cv, :);
V = innerjoin(V, unique(OK(:, {'subject','age_group'})), 'Keys', 'subject');
writetable(V, fullfile(outDir, 'GC1_STRIDE_TIME_VARIANCE_SPLIT.csv'));
fprintf('Stride time: share of variance between trials (subject x condition x leg, n = %d)\n', height(V));
disp(groupsummary(V, {'condition'}, 'median', {'between_share','cv_pooled','cv_within'}));
disp(groupsummary(V, {'age_group','condition'}, 'median', {'between_share','cv_pooled','cv_within'}));

%% D. independent recomputation for two files
fprintf('\nD. Independent recomputation (BTK event times in seconds)\n');
files = strings(0);
for grp = ["JeunesEnfants","Adultes"]
    T = GC(GC.age_group == grp & GC.condition == "High", :);
    [gg, F] = findgroups(T.source_file);
    n = splitapply(@numel, T.cycle_in_trial, gg);
    [~, im] = max(n);
    files(end+1) = F(im); %#ok<SAGROW>
end
c3d = dir(fullfile(G.io.c3d_dir, '**', '*.c3d'));
REC = table();
for f = files
    k = find(string({c3d.name}) == f, 1);
    R = recompute_file(fullfile(c3d(k).folder, c3d(k).name), C);
    T = GC(GC.source_file == f, {'leg','cycle_in_trial','stride_time_s','stance_pct','speed_mps','speed_source'});
    J = innerjoin(R, T, 'Keys', {'leg','cycle_in_trial'});
    J.source_file = repmat(f, height(J), 1);
    REC = [REC; J]; %#ok<AGROW>
    fprintf('%s: %d cycles | max |d stride time| %.4f s | max |d stance| %.2f points | max rel |d speed| %.3f%%\n', ...
        f, height(J), max(abs(J.stride_time_s - J.stride_time_s_indep)), ...
        max(abs(J.stance_pct - J.stance_pct_indep)), ...
        100 * max(abs(J.speed_mps - J.speed_mps_indep) ./ J.speed_mps_indep));
end
writetable(REC, fullfile(outDir, 'GC1_INDEPENDENT_RECOMPUTE.csv'));

%% figures
S = C.plotting;
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 16], 'Visible', 'off');
tl = tiledlayout(fig, 2, 4, 'TileSpacing', 'compact', 'Padding', 'compact');
pv = ["stance_pct","double_support_pct","cadence_spm","cadence_dimless", ...
    "speed_dimless","stride_length_norm","step_width_m","step_width_norm"];
lbl = ["Stance (% cycle)","Double support (% cycle)","Cadence (steps/min)","Step frequency \times \surd(L0/g)", ...
    "Speed / \surd(gL0)","Stride length / L0","Step width (m)","Step width / L0"];
for i = 1:numel(pv)
    ax = nexttile(tl); hold(ax, 'on');
    b = boxchart(ax, OK.age_group, OK.(pv(i)), 'GroupByColor', OK.condition, 'MarkerStyle', '.', 'MarkerSize', 3);
    for c = 1:numel(b), b(c).BoxFaceColor = S.colors.(char(C.plotting.condition_order(c))); b(c).MarkerColor = b(c).BoxFaceColor; end
    ax.XTickLabel = arrayfun(@(a) char(S.labels.(char(a))), C.plotting.age_order, 'UniformOutput', false);
    ylabel(ax, lbl(i)); grid(ax, 'on'); box(ax, 'off');
    if i == 1, legend(ax, b, cellstr(C.plotting.condition_order), 'Location', 'southwest', 'Box', 'off'); end
end
title(tl, 'GC1: per-cycle gait parameters (QC-ok cycles)');
exportgraphics(fig, fullfile(outDir, 'GC1_DISTRIBUTIONS.png'), 'Resolution', 200);
close(fig);

fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 22 8], 'Visible', 'off');
tl = tiledlayout(fig, 1, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
P.pos = categorical(P.pos, ["first","middle","last"]);
rv = ["speed_dimless_ratio","stride_time_s_ratio","stance_pct_ratio"];
rl = ["Speed / trial middle","Stride time / trial middle","Stance / trial middle"];
for i = 1:3
    ax = nexttile(tl); hold(ax, 'on');
    b = boxchart(ax, P.pos, P.(rv(i)), 'GroupByColor', P.condition, 'MarkerStyle', '.', 'MarkerSize', 3);
    for c = 1:numel(b), b(c).BoxFaceColor = S.colors.(char(C.plotting.condition_order(c))); b(c).MarkerColor = b(c).BoxFaceColor; end
    yline(ax, 1, ':'); ylim(ax, [0.7 1.3]); ylabel(ax, rl(i)); grid(ax, 'on'); box(ax, 'off');
    if i == 1, legend(ax, b, cellstr(C.plotting.condition_order), 'Location', 'southwest', 'Box', 'off'); end
end
title(tl, 'GC1: first and last cycle of each trial vs the middle cycles');
exportgraphics(fig, fullfile(outDir, 'GC1_POSITION_IN_TRIAL.png'), 'Resolution', 200);
close(fig);

fprintf('\nOutputs in %s\n', outDir);
diary off

% ---------------------------------------------------------------------------

function s = between_trial_share(x, trial)
    [g, ~] = findgroups(trial);
    m = splitapply(@mean, x, g);
    s = sum((m(g) - mean(x)).^2) / sum((x - mean(x)).^2);
end

function c = within_trial_cv(x, trial)
% CV of the deviations from each trial's mean, relative to the overall mean
    [g, ~] = findgroups(trial);
    m = splitapply(@mean, x, g);
    d = x - m(g);
    n = numel(x); k = max(g);
    c = 100 * sqrt(sum(d.^2) / max(n - k, 1)) / mean(x);
end

function R = recompute_file(path, C)
% Stride time and stance from the event times (s); pelvis speed from the
% marker frames of those times. No EMG-sample conversion involved.
    acq = btkReadAcquisition(path);
    cleanup = onCleanup(@() btkCloseAcquisition(acq));
    ev = btkGetEvents(acq);
    mk = btkGetMarkers(acq);
    fs = btkGetPointFrequency(acq);
    ff = btkGetFirstFrame(acq);
    X = [];
    for m = C.gait.markers.pelvis
        if ~isfield(mk, char(m)), X = nan(btkGetPointFrameNumber(acq), 3); break; end
        xyz = double(mk.(char(m))); xyz(all(xyz == 0, 2), :) = NaN;
        X = cat(3, X, xyz);
    end
    pel = mean(X, 3);
    fr = @(t) round(t * fs) - ff + 1;
    rows = {};
    for leg = ["left" "right"]
        hs = sort(first_field(ev, C.a_extract_raw.events.hs.([char(leg) '_candidates'])));
        to = sort(first_field(ev, C.a_extract_raw.events.to.([char(leg) '_candidates'])));
        for k = 1:numel(hs) - 1
            st = hs(k+1) - hs(k);
            t1 = to(to > hs(k) & to < hs(k+1));
            stance = NaN; if ~isempty(t1), stance = 100 * (t1(1) - hs(k)) / st; end
            d = pel(fr(hs(k+1)), 1:2) - pel(fr(hs(k)), 1:2);
            if any(~isfinite(d))   % no pelvis markers: heel, as gait_extract_cycles does
                hm = char(C.gait.markers.(leg).heel(1));
                h = double(mk.(hm)); h(all(h == 0, 2), :) = NaN;
                d = h(fr(hs(k+1)), 1:2) - h(fr(hs(k)), 1:2);
            end
            rows(end+1, :) = {leg, k, st, stance, norm(d) / 1000 / st}; %#ok<AGROW>
        end
    end
    R = cell2table(rows, 'VariableNames', {'leg','cycle_in_trial','stride_time_s_indep','stance_pct_indep','speed_mps_indep'});
end

function t = first_field(ev, candidates)
    t = [];
    for c = string(candidates)
        if isfield(ev, char(c)), t = ev.(char(c)); return; end
    end
end
