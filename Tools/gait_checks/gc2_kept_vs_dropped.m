% GC2_KEPT_VS_DROPPED  Gait check 2 (read-only): are the cycles kept for
% coherence representative of the participant's gait on that surface?
%
% For each coherence dataset (pair x band mask of stage f, as stage g read it),
% every gait cycle that passed the gait QC is labelled kept or dropped.
%
%   A. Keep rate per age group x surface, and a logistic mixed model
%      kept ~ age_group * condition + (1|subject). Does the EMG QC drop more
%      cycles on the uneven surfaces, or in some age groups?
%   B. Kept vs dropped within the same leg signal (subject x condition x leg,
%      included for the pair, at least one kept and one dropped cycle):
%      d = mean(kept) - mean(dropped), averaged over legs per participant x
%      condition, then  d ~ condition + (1|subject)  (does the difference
%      depend on the surface?) and per-surface estimates with 95% CI.
%      Measures: speed, stride time, stride length (% of the leg's mean),
%      step width (cm), stance and double support (points), and the absolute
%      deviation of stride time and speed from the leg's median (points of %;
%      a per-cycle variability proxy: kept cycles closer to the median would
%      mean the selection keeps the regular strides).
%   C. Stride-time CV on the kept cycles vs on all cycles of the same leg
%      (legs with >= C.gait.params.min_cycles_for_cv kept cycles and at least
%      one dropped cycle).
%
% Reads   GAIT_CYCLES.mat (gait_extract_cycles), FINAL_PAIRED_SIGNALS_<BAND>.mat
%         (stage f), <subject>_RAW_CYCLES_CONCAT.mat (stage a), the metadata
% Writes  Results/gait_checks/gc2_kept_vs_dropped/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
G = C.gait;
HC = C.h_stats;
outDir = fullfile(C.paths.results_dir, 'gait_checks', 'gc2_kept_vs_dropped');
if ~isfolder(outDir), mkdir(outDir); end
if isfile(fullfile(outDir, 'gc2.log')), delete(fullfile(outDir, 'gc2.log')); end
diary(fullfile(outDir, 'gc2.log')); diary on

L = load(G.io.cycles_mat, 'GAIT_CYCLES');
GC = L.GAIT_CYCLES;
META = read_gait_metadata(G.io.metadata_csv, C);
GC = innerjoin(GC, META(:, {'subject','age_years','age_group','L0_m'}), 'Keys', 'subject');
GC.speed_dimless = GC.speed_mps ./ sqrt(G.params.g .* GC.L0_m);
GC.stride_length_norm = GC.stride_length_m ./ GC.L0_m;
OK = GC(GC.qc_ok, :);
OK.key = OK.subject + "|" + OK.condition + "|" + OK.leg + "|" + OK.trial_id + "|" + string(OK.hs_sample);
OK.unit = OK.subject + "|" + OK.condition + "|" + OK.leg;

% per-cycle deviation from the leg's median (all QC-ok cycles of that leg and surface)
[gu, ~] = findgroups(OK.unit);
for v = ["stride_time_s","speed_dimless"]
    med = splitapply(@(x) median(x, 'omitnan'), OK.(v), gu);
    OK.(v + "_absdev_pct") = 100 * abs(OK.(v) - med(gu)) ./ med(gu);
end

%% kept cycles of every dataset
bands = string(fieldnames(G.io.final_paired_mat_band))';
pairs = string(HC.analysis.pairs_to_analyze);
rawCache = containers.Map();
DS = struct('pair', {}, 'band', {}, 'kept_keys', {}, 'units', {});
for band = bands
    varName = "FINAL_PAIRED_SIGNALS_" + upper(band);
    fprintf('Loading %s ...\n', varName);
    F = load(G.io.final_paired_mat_band.(band), varName);
    FP = F.(varName); clear F
    for pair = pairs
        keys = strings(0, 1); units = strings(0, 1);
        for subj = string(fieldnames(FP))'
            for cond = string(fieldnames(FP.(subj)))'
                for leg = string(fieldnames(FP.(subj).(cond)))'
                    if ~isfield(FP.(subj).(cond).(leg), pair), continue; end
                    P = FP.(subj).(cond).(leg).(pair);
                    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk, continue; end
                    E1 = raw_cycle_entry(rawCache, C.paths.raw_dir, subj, cond, leg, P);
                    keep = find(logical(P.pair_cycle_keep_mask(:)));
                    [ok, k1] = ismember(P.cycle_starts(keep), E1.cycle_starts);
                    k1 = k1(ok);
                    tid = string(E1.trial_id(k1)); tid = tid(:);
                    os = double(E1.orig_start(k1)); os = os(:);
                    keys = [keys; subj + "|" + cond + "|" + leg + "|" + tid + "|" + string(os)]; %#ok<AGROW>
                    units(end+1, 1) = subj + "|" + cond + "|" + leg; %#ok<SAGROW>
                end
            end
        end
        DS(end+1) = struct('pair', pair, 'band', band, 'kept_keys', keys, 'units', units); %#ok<SAGROW>
        fprintf('  %s %s: %d included leg signals, %d kept cycles (%d found among QC-ok gait cycles)\n', ...
            pair, band, numel(units), numel(keys), sum(ismember(keys, OK.key)));
    end
    clear FP
end

%% A-C per dataset
measures = ["speed_dimless","stride_time_s","stride_length_norm","step_width_m", ...
    "stance_pct","double_support_pct","stride_time_s_absdev_pct","speed_dimless_absdev_pct"];
scaleType = ["pct","pct","pct","cm","pts","pts","pts","pts"];
RATE = table(); GLME = table(); DIFF = table(); DTEST = table(); CVT = table(); CVTEST = table();
for d = 1:numel(DS)
    tag = DS(d).pair + " " + DS(d).band;
    T = OK;
    T.kept = ismember(T.key, DS(d).kept_keys);
    T.included = ismember(T.unit, DS(d).units);

    % A. keep rate (all QC-ok cycles of the participants in the gait data)
    R = groupsummary(T, {'age_group','condition'}, 'mean', {'kept','included'});
    R.dataset = repmat(tag, height(R), 1);
    RATE = [RATE; R]; %#ok<AGROW>
    Tg = T;
    Tg.age_group = categorical(Tg.age_group, cellstr(C.plotting.age_order));
    Tg.condition = categorical(Tg.condition, cellstr(C.plotting.condition_order));
    Tg.subject = categorical(Tg.subject);
    gl = fitglme(Tg, 'kept ~ age_group * condition + (1|subject)', 'Distribution', 'binomial', ...
        'DummyVarCoding', 'effects');
    A = anova(gl);
    terms = string(A.Term);
    if d == 1, disp(A); end
    for t = ["age_group","condition","age_group:condition"]
        k = find(terms == t | terms == join(flip(split(t, ":")), ":"), 1);
        if isempty(k), warning('Term %s not in the GLME anova', t); continue; end
        GLME = [GLME; table(tag, t, A.FStat(k), A.DF1(k), A.DF2(k), A.pValue(k), ...
            'VariableNames', {'dataset','term','F','df1','df2','p'})]; %#ok<AGROW>
    end

    % B. kept - dropped within included legs
    Ti = T(T.included, :);
    [gu, U] = findgroups(Ti(:, {'subject','condition','leg','age_group'}));
    U.n_kept = splitapply(@sum, Ti.kept, gu);
    U.n_dropped = splitapply(@(k) sum(~k), Ti.kept, gu);
    for i = 1:numel(measures)
        v = measures(i);
        mk = splitapply(@(x, k) mean(x(k), 'omitnan'), Ti.(v), Ti.kept, gu);
        md = splitapply(@(x, k) mean(x(~k), 'omitnan'), Ti.(v), Ti.kept, gu);
        ma = splitapply(@(x) mean(x, 'omitnan'), Ti.(v), gu);
        switch scaleType(i)
            case "pct", U.(v) = 100 * (mk - md) ./ ma;
            case "cm",  U.(v) = 100 * (mk - md);
            otherwise,  U.(v) = mk - md;
        end
    end
    Uc = U(U.n_kept >= 1 & U.n_dropped >= 1, :);
    S = average_legs(Uc, measures);
    S.dataset = repmat(tag, height(S), 1);
    DIFF = [DIFF; S]; %#ok<AGROW>
    fprintf('\n%s: %d of %d included legs have kept and dropped cycles (%d participants)\n', ...
        tag, height(Uc), height(U), numel(unique(Uc.subject)));
    DTEST = [DTEST; diff_tests(S, measures, tag, HC, C)]; %#ok<AGROW>

    % C. stride-time CV, kept vs all cycles of the leg
    cvk = splitapply(@(x, k) cv_pct(x(k), G.params.min_cycles_for_cv), Ti.stride_time_s, Ti.kept, gu);
    cva = splitapply(@(x) cv_pct(x, G.params.min_cycles_for_cv), Ti.stride_time_s, gu);
    V = U(:, {'subject','condition','leg','age_group','n_kept','n_dropped'});
    V.cv_kept = cvk; V.cv_all = cva; V.cv_kept_minus_all = cvk - cva;
    % legs with nothing dropped have cv_kept = cv_all by construction: left out
    V = V(isfinite(V.cv_kept) & isfinite(V.cv_all) & V.n_dropped >= 1, :);
    Sv = average_legs(V, ["cv_kept","cv_all","cv_kept_minus_all"]);
    Sv.dataset = repmat(tag, height(Sv), 1);
    CVT = [CVT; Sv]; %#ok<AGROW>
    CVTEST = [CVTEST; diff_tests(Sv, "cv_kept_minus_all", tag, HC, C)]; %#ok<AGROW>
end

RATE.Properties.VariableNames = strrep(RATE.Properties.VariableNames, 'mean_', 'share_');
writetable(RATE, fullfile(outDir, 'GC2_KEEP_RATE.csv'));
writetable(GLME, fullfile(outDir, 'GC2_KEEP_RATE_GLME.csv'));
writetable(DIFF, fullfile(outDir, 'GC2_KEPT_MINUS_DROPPED_PARTICIPANTS.csv'));
writetable(DTEST, fullfile(outDir, 'GC2_KEPT_MINUS_DROPPED_TESTS.csv'));
writetable(CVT, fullfile(outDir, 'GC2_CV_KEPT_VS_ALL_PARTICIPANTS.csv'));
writetable(CVTEST, fullfile(outDir, 'GC2_CV_KEPT_VS_ALL_TESTS.csv'));

fprintf('\nA. Share of QC-ok gait cycles kept (all participants):\n');
disp(unstack(RATE(:, {'dataset','age_group','condition','share_kept'}), 'share_kept', 'condition'));
fprintf('Logistic mixed model kept ~ age_group * condition + (1|subject):\n');
disp(GLME);
fprintf('B. Kept - dropped (participant means; per surface estimate [95%% CI]; F test of surface):\n');
disp(DTEST(:, {'dataset','measure','unit','level','estimate','ci_low','ci_high','p'}));
fprintf('C. Stride-time CV, kept - all cycles of the leg:\n');
disp(CVTEST(:, {'dataset','measure','unit','level','estimate','ci_low','ci_high','p'}));
disp(groupsummary(CVT, {'dataset','condition'}, 'mean', {'cv_kept','cv_all'}));

%% figures
S = C.plotting;
conds = C.plotting.condition_order;
dsTags = unique(DTEST.dataset, 'stable');
mk = {'o','s','^','d'};
lbl = struct('speed_dimless', 'Speed (% of leg mean)', 'stride_time_s', 'Stride time (%)', ...
    'stride_length_norm', 'Stride length (%)', 'step_width_m', 'Step width (cm)', ...
    'stance_pct', 'Stance (points)', 'double_support_pct', 'Double support (points)', ...
    'stride_time_s_absdev_pct', '|Stride time - median| (points)', ...
    'speed_dimless_absdev_pct', '|Speed - median| (points)', 'cv_kept_minus_all', 'Stride-time CV (points)');
allTests = [DTEST; CVTEST];
plotMeasures = [measures, "cv_kept_minus_all"];
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 15], 'Visible', 'off');
tl = tiledlayout(fig, 3, 3, 'TileSpacing', 'compact', 'Padding', 'compact');
for i = 1:numel(plotMeasures)
    ax = nexttile(tl); hold(ax, 'on');
    yline(ax, 0, '-', 'Color', [0.6 0.6 0.6]);
    for j = 1:numel(dsTags)
        for c = 1:numel(conds)
            r = allTests(allTests.dataset == dsTags(j) & allTests.measure == plotMeasures(i) & allTests.level == conds(c), :);
            if isempty(r), continue; end
            x = c + (j - (numel(dsTags) + 1) / 2) * 0.15;
            col = S.colors.(char(conds(c)));
            plot(ax, [x x], [r.ci_low r.ci_high], '-', 'Color', col, 'LineWidth', 1);
            plot(ax, x, r.estimate, mk{j}, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'k', 'MarkerSize', 5);
        end
    end
    ax.XTick = 1:numel(conds); ax.XTickLabel = cellstr(conds); xlim(ax, [0.5 numel(conds) + 0.5]);
    ylabel(ax, lbl.(char(plotMeasures(i)))); grid(ax, 'on'); box(ax, 'off');
    if i == 1   % legend for the datasets (marker shape), drawn with grey dummies
        hd = gobjects(numel(dsTags), 1);
        for j = 1:numel(dsTags)
            hd(j) = plot(ax, NaN, NaN, mk{j}, 'MarkerFaceColor', [0.7 0.7 0.7], 'MarkerEdgeColor', 'k', 'MarkerSize', 5);
        end
        lg = legend(ax, hd, cellstr(dsTags), 'Location', 'best', 'Box', 'off', 'Interpreter', 'none');
        lg.FontSize = 7;
    end
end
title(tl, 'GC2: kept minus dropped cycles of the same leg (participant means, 95% CI)');
exportgraphics(fig, fullfile(outDir, 'GC2_KEPT_MINUS_DROPPED.png'), 'Resolution', 200);
close(fig);

fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 7], 'Visible', 'off');
tl = tiledlayout(fig, 1, numel(dsTags), 'TileSpacing', 'compact', 'Padding', 'compact');
for j = 1:numel(dsTags)
    ax = nexttile(tl); hold(ax, 'on');
    R = RATE(RATE.dataset == dsTags(j), :);
    for c = 1:numel(conds)
        r = R(R.condition == conds(c), :);
        [~, ia] = ismember(C.plotting.age_order, r.age_group);
        plot(ax, 1:4, 100 * r.share_kept(ia), ['-' mk{c}], 'Color', S.colors.(char(conds(c))), ...
            'MarkerFaceColor', S.colors.(char(conds(c))), 'LineWidth', 1.2);
    end
    ax.XTick = 1:4; ax.XTickLabel = arrayfun(@(a) char(S.labels.(char(a))), C.plotting.age_order, 'UniformOutput', false);
    ylim(ax, [0 100]); ylabel(ax, 'Cycles kept (%)'); title(ax, dsTags(j), 'Interpreter', 'none');
    grid(ax, 'on'); box(ax, 'off');
    if j == 1, legend(ax, cellstr(conds), 'Location', 'southwest', 'Box', 'off'); end
end
exportgraphics(fig, fullfile(outDir, 'GC2_KEEP_RATE.png'), 'Resolution', 200);
close(fig);

fprintf('\nOutputs in %s\n', outDir);
diary off

% ---------------------------------------------------------------------------

function S = average_legs(U, vars)
    [g, S] = findgroups(U(:, {'subject','condition','age_group'}));
    S.n_legs = splitapply(@numel, U.subject, g);
    for v = string(vars)
        S.(v) = splitapply(@(x) mean(x, 'omitnan'), U.(v), g);
    end
end

function R = diff_tests(S, measures, tag, HC, C)
% Per measure: F test of surface on the participant differences, and the
% per-surface estimate (cell-means model) with 95% CI and its p against 0.
    S.subject = categorical(S.subject);
    S.condition = categorical(S.condition, cellstr(C.plotting.condition_order));
    R = table();
    for v = string(measures)
        Sm = S(isfinite(S.(v)), :);
        m = fit_h_lme(Sm, char(v + " ~ condition + (1|subject)"), HC);
        st = get_lme_term_stats(m, HC, "condition");
        mi = get_lme_term_stats(m, HC, "(Intercept)");   % mean over surfaces (effects coding)
        m0 = fitlme(Sm, char(v + " ~ -1 + condition + (1|subject)"), 'DummyVarCoding', 'full', 'FitMethod', 'REML');
        [~, ~, FE] = fixedEffects(m0, 'DFMethod', 'satterthwaite');
        unit = "pct"; if contains(v, "absdev") || ismember(v, ["stance_pct","double_support_pct"]) || startsWith(v, "cv"), unit = "pts"; end
        if v == "step_width_m", unit = "cm"; end
        R = [R; table(tag, v, unit, "surface_F_test", NaN, NaN, NaN, st.p, height(Sm), numel(unique(Sm.subject)), ...
            'VariableNames', {'dataset','measure','unit','level','estimate','ci_low','ci_high','p','n_rows','n_subjects'})]; %#ok<AGROW>
        R = [R; table(tag, v, unit, "all", mi.estimate, mi.ci_low, mi.ci_high, mi.p, height(Sm), numel(unique(Sm.subject)), ...
            'VariableNames', R.Properties.VariableNames)]; %#ok<AGROW>
        for k = 1:height(FE)
            lvl = erase(string(FE.Name{k}), "condition_");
            R = [R; table(tag, v, unit, lvl, FE.Estimate(k), FE.Lower(k), FE.Upper(k), FE.pValue(k), ...
                sum(Sm.condition == lvl), numel(unique(Sm.subject(Sm.condition == lvl))), ...
                'VariableNames', R.Properties.VariableNames)]; %#ok<AGROW>
        end
    end
end

function c = cv_pct(x, minN)
    x = x(isfinite(x));
    if numel(x) < minN, c = NaN; else, c = 100 * std(x) / mean(x); end
end

function E1 = raw_cycle_entry(cache, rawDir, subj, cond, leg, P)
% Stage a cycle table of the pair's first muscle (as gait_participant_tables).
    if ~isKey(cache, char(subj))
        R = load(fullfile(rawDir, subj + "_RAW_CYCLES_CONCAT.mat"), 'CYCLES_SIGNAL_RAW');
        cache(char(subj)) = R.CYCLES_SIGNAL_RAW.(subj);
    end
    S = cache(char(subj));
    field = string(P.muscles{1});
    if ~endsWith(field, "_Concat"), field = field + "_Concat"; end
    E1 = S.(cond).(leg).(field);
end
