% EX2_GAIT_DISTURBANCE  Exploratory (post hoc, read-only): "disturbed" measured
% by each participant's own gait change instead of the surface label.
%
% Per participant, the change from Flat to the disturbed surfaces:
%   Disturbed - Flat   mean(Medium, High) - Flat   (needs all three surfaces)
%   High - Flat                                     (secondary)
% for coherence (AUC_norm, per pair x band, stage h subject table) and for four
% gait parameters: stride length (leg-length normalised), step width,
% stride-time CV and stride-length CV. Speed is left out (its between/within
% part is already tested in gait_stats); double support is left out because
% its surface effect flips sign with an independent event detection
% (docs/gait_manipulation_check.md §3).
%
% Disturbance score = PC1 of the z-scored gait changes (all gait cycles of each
% participant, GAIT_PARAMETERS_ALL_CYCLES.csv), oriented so that a larger
% score means a larger increase in stride-time CV. Then, one row per
% participant, per pair x band:
%   dCoh ~ disturbance_z + AgeYears_z            (and each gait change alone)
% Holm across the 4 pair x band models of each predictor and change definition.
% Responders (score above the median) vs non-responders: dCoh adjusted for age,
% descriptive. Sensitivity: the gait changes of the cycles kept for each pair x
% band (GAIT_PARAMETERS_COHERENCE_CYCLES.csv), projected on the same PC1.
%
% Reads   Results/bands_<set>/h_coherence_stats_pair_phase_main<suffix>/tables/T_subject_after_leg_average.csv
%         Results/bands_<set>/gait_parameters/GAIT_PARAMETERS_{ALL,COHERENCE}_CYCLES.csv
% Writes  Results/exploratory/ex2_gait_disturbance/
%           EX2_DISTURBANCE_SCORE.csv      per participant: gait changes, score, age
%           EX2_PC1_LOADINGS.csv
%           EX2_MODELS.csv                 dCoh ~ predictor + age, all predictors
%           EX2_RESPONDERS.csv
%           EX2_LOADINGS.png, EX2_DCOH_VS_DISTURBANCE.png

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root, 'startup.m')); addpath(fullfile(root, 'Tools', 'validity_checks'));
C = config_emg();
HC = C.h_stats;
St = vc_style();
outDir = fullfile(root, 'Results', 'exploratory', 'ex2_gait_disturbance');
if ~isfolder(outDir), mkdir(outDir); end

pairs = string(HC.analysis.pairs_to_analyze);
bands = string(C.shared_wavelet.band_names);
ageOrder = string(C.plotting.age_order);
gaitVars = ["stride_length_norm", "step_width_m", "cv_stride_time_pct", "cv_stride_length_pct"];
gaitLab  = ["Stride length (norm.)", "Step width", "Stride-time CV", "Stride-length CV"];
defs = ["Disturbed - Flat", "High - Flat"];

%% 1. Inputs
T = readtable(fullfile(HC.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
GA = readtable(fullfile(C.paths.band_results_dir, 'gait_parameters', 'GAIT_PARAMETERS_ALL_CYCLES.csv'), 'TextType', 'string');
GC = readtable(fullfile(C.paths.band_results_dir, 'gait_parameters', 'GAIT_PARAMETERS_COHERENCE_CYCLES.csv'), 'TextType', 'string');

[subjAll, ia] = unique(T.subject);
AGE = table(subjAll, T.AgeYears(ia), T.AgeYears_z(ia), T.age_group(ia), 'VariableNames', {'subject', 'AgeYears', 'AgeYears_z', 'age_group'});

%% 2. Gait changes and the disturbance score (all gait cycles)
D = AGE;
for d = defs
    for v = gaitVars
        D.(col(d, v)) = arrayfun(@(s) delta(GA(GA.subject == s, :), v, d), D.subject);
    end
end
okScore = all(isfinite(D{:, col(defs(1), gaitVars)}), 2);
Z = D{okScore, col(defs(1), gaitVars)};
mu = mean(Z, 1); sd = std(Z, 0, 1);
[coeff, score, ~, ~, expl] = pca((Z - mu) ./ sd);
w = coeff(:, 1);
if w(gaitVars == "cv_stride_time_pct") < 0, w = -w; end       % larger score = larger increase in stride-time CV
scoreFun = @(X) ((X - mu) ./ sd) * w;
D.disturbance = nan(height(D), 1);
D.disturbance(okScore) = scoreFun(Z);
for d = defs(2:end)                                           % High - Flat projected on the same PC1
    X = D{:, col(d, gaitVars)}; ok = all(isfinite(X), 2);
    D.("disturbance__" + tag(d)) = nan(height(D), 1);
    D.("disturbance__" + tag(d))(ok) = scoreFun(X(ok, :));
end
D.("disturbance__" + tag(defs(1))) = D.disturbance;
LOAD = table(gaitVars', gaitLab', w, coeff(:, 1), 'VariableNames', {'gait_change', 'label', 'pc1_loading', 'pc1_loading_raw_sign'});
LOAD.variance_explained_pc1_pct = repmat(expl(1), numel(gaitVars), 1);
LOAD.variance_explained_pc2_pct = repmat(expl(2), numel(gaitVars), 1);
LOAD.n_participants = repmat(sum(okScore), numel(gaitVars), 1);
LOAD.mean_change = mu'; LOAD.sd_change = sd';
[rAge, pAge] = corr(D.disturbance(okScore), D.AgeYears(okScore), 'Type', 'Spearman');
LOAD.spearman_score_vs_age = repmat(rAge, numel(gaitVars), 1);
LOAD.p_score_vs_age = repmat(pAge, numel(gaitVars), 1);
writetable(LOAD, fullfile(outDir, 'EX2_PC1_LOADINGS.csv'));
disp(LOAD(:, {'gait_change', 'pc1_loading', 'mean_change', 'variance_explained_pc1_pct', 'spearman_score_vs_age', 'p_score_vs_age'}));

%% 3. Coherence changes and models
rows = {}; resp = {};
medScore = median(D.disturbance, 'omitnan');
for p = pairs
    for b = bands
        dv = char(b + "_AUC_norm");
        Tp = T(T.pair_name == p, :);
        for d = defs
            M = D;
            M.dcoh = arrayfun(@(s) delta(Tp(Tp.subject == s, :), string(dv), d), M.subject);

            % gait of the cycles kept for this pair x band (sensitivity), projected on the same PC1
            Gp = GC(GC.pair_name == p & GC.band == b, :);
            Xc = nan(height(M), numel(gaitVars));
            for iv = 1:numel(gaitVars)
                Xc(:, iv) = arrayfun(@(s) delta(Gp(Gp.subject == s, :), gaitVars(iv), d), M.subject);
            end
            M.disturbance_coh_cycles = nan(height(M), 1);
            okc = all(isfinite(Xc), 2); M.disturbance_coh_cycles(okc) = scoreFun(Xc(okc, :));

            preds = ["disturbance__" + tag(d), "disturbance_coh_cycles", col(d, gaitVars)];
            plab  = ["Disturbance score (all cycles)", "Disturbance score (coherence cycles)", gaitLab];
            for ip = 1:numel(preds)
                x = M.(preds(ip));
                ok = isfinite(M.dcoh) & isfinite(x) & isfinite(M.AgeYears_z);
                if sum(ok) < 10, continue; end
                Tm = table(M.dcoh(ok), (x(ok) - mean(x(ok))) ./ std(x(ok)), M.AgeYears_z(ok), 'VariableNames', {'dcoh', 'x_z', 'AgeYears_z'});
                lm = fitlm(Tm, 'dcoh ~ x_z + AgeYears_z');
                ci = coefCI(lm);
                k = find(string(lm.CoefficientNames) == "x_z");
                ka = find(string(lm.CoefficientNames) == "AgeYears_z");
                rows(end+1, :) = {p, b, d, preds(ip), plab(ip), sum(ok), mean(Tm.dcoh), ...
                    lm.Coefficients.Estimate(k), ci(k, 1), ci(k, 2), lm.Coefficients.pValue(k), ...
                    lm.Coefficients.Estimate(ka), lm.Coefficients.pValue(ka), lm.Rsquared.Ordinary}; %#ok<SAGROW>
            end

            % responders (score above the median, all-cycles Disturbed - Flat score) vs non-responders
            ok = isfinite(M.dcoh) & isfinite(M.disturbance) & isfinite(M.AgeYears_z);
            Tr = table(M.dcoh(ok), double(M.disturbance(ok) > medScore), M.AgeYears_z(ok), 'VariableNames', {'dcoh', 'responder', 'AgeYears_z'});
            lr = fitlm(Tr, 'dcoh ~ responder + AgeYears_z');
            cr = coefCI(lr); kr = find(string(lr.CoefficientNames) == "responder");
            resp(end+1, :) = {p, b, d, sum(Tr.responder == 1), sum(Tr.responder == 0), ...
                mean(Tr.dcoh(Tr.responder == 1)), mean(Tr.dcoh(Tr.responder == 0)), ...
                lr.Coefficients.Estimate(kr), cr(kr, 1), cr(kr, 2), lr.Coefficients.pValue(kr)}; %#ok<SAGROW>

            if d == defs(1)
                PLOT.(char(p + "_" + b)) = M;
            end
        end
    end
end

MOD = cell2table(rows, 'VariableNames', {'pair_name', 'band', 'change', 'predictor', 'predictor_label', 'n', 'mean_dcoh', ...
    'est_per_sd', 'ci_low', 'ci_high', 'p', 'est_age_per_sd', 'p_age', 'r2'});
MOD.p_holm = nan(height(MOD), 1);
G = findgroups(MOD.change, MOD.predictor);
for g = unique(G)'
    m = G == g;
    s = apply_pairwise_p_correction(struct('p', num2cell(MOD.p(m))), 'holm');
    MOD.p_holm(m) = [s.p]';
end
MOD.holm_family = repmat("this predictor and change across the 4 pair x band models", height(MOD), 1);
RESP = cell2table(resp, 'VariableNames', {'pair_name', 'band', 'change', 'n_responders', 'n_non_responders', ...
    'mean_dcoh_responders', 'mean_dcoh_non_responders', 'diff_adj_age', 'ci_low', 'ci_high', 'p_uncorrected'});

writetable(D, fullfile(outDir, 'EX2_DISTURBANCE_SCORE.csv'));
writetable(MOD, fullfile(outDir, 'EX2_MODELS.csv'));
writetable(RESP, fullfile(outDir, 'EX2_RESPONDERS.csv'));
disp(MOD(:, {'pair_name', 'band', 'change', 'predictor_label', 'n', 'mean_dcoh', 'est_per_sd', 'ci_low', 'ci_high', 'p', 'p_holm'}));
disp(RESP);

%% 4. Figures
f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 16 8]);
tl = tiledlayout(f, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
ax = nexttile(tl);
barh(ax, flipud(w), 'FaceColor', St.cond_cols(2, :), 'EdgeColor', 'none');
set(ax, 'YTick', 1:numel(gaitVars), 'YTickLabel', fliplr(gaitLab), 'FontSize', 8, 'TickDir', 'out', 'Box', 'off');
xline(ax, 0, ':', 'Color', St.ink); grid(ax, 'on'); ax.GridColor = St.grid;
xlabel(ax, 'PC1 loading', 'FontSize', 8);
title(ax, sprintf('Disturbance score = PC1 (%.0f%% of variance), n = %d', expl(1), sum(okScore)), 'FontSize', 8, 'FontWeight', 'normal');
ax = nexttile(tl); hold(ax, 'on');
for ig = 1:numel(ageOrder)
    m = okScore & D.age_group == ageOrder(ig);
    scatter(ax, D.AgeYears(m), D.disturbance(m), 22, St.age_cols(ig, :), 'filled', St.age_markers{ig}, 'MarkerEdgeColor', St.ink);
end
yline(ax, 0, ':', 'Color', St.ink);
set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridColor = St.grid;
xlabel(ax, 'Age (years)', 'FontSize', 8); ylabel(ax, 'Disturbance score', 'FontSize', 8);
title(ax, sprintf('Score vs age: Spearman %.2f, p = %.3g', rAge, pAge), 'FontSize', 8, 'FontWeight', 'normal');
legend(ax, cellstr(display_label(ageOrder, C)), 'Location', 'best', 'Box', 'off', 'FontSize', 7);
exportgraphics(f, fullfile(outDir, 'EX2_LOADINGS.png'), 'Resolution', 200);
close(f);

f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 13]);
tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
for p = pairs
    for b = bands
        M = PLOT.(char(p + "_" + b));
        ax = nexttile(tl); hold(ax, 'on');
        for ig = 1:numel(ageOrder)
            m = M.age_group == ageOrder(ig) & isfinite(M.dcoh) & isfinite(M.disturbance);
            scatter(ax, M.disturbance(m), M.dcoh(m), 22, St.age_cols(ig, :), 'filled', St.age_markers{ig}, 'MarkerEdgeColor', St.ink);
        end
        ok = isfinite(M.dcoh) & isfinite(M.disturbance);
        c = polyfit(M.disturbance(ok), M.dcoh(ok), 1); xs = linspace(min(M.disturbance(ok)), max(M.disturbance(ok)), 2);
        plot(ax, xs, polyval(c, xs), '-', 'Color', St.ink, 'LineWidth', 1);
        yline(ax, 0, ':', 'Color', St.ink); xline(ax, medScore, '--', 'Color', St.grid);
        r = MOD(MOD.pair_name == p & MOD.band == b & MOD.change == defs(1) & MOD.predictor == "disturbance__" + tag(defs(1)), :);
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridColor = St.grid;
        title(ax, {sprintf('%s | %s', strrep(p, '_', '–'), b), ...
            sprintf('%+.3f per SD of score, p_{Holm} = %.3f (age-adjusted, n = %d)', r.est_per_sd, r.p_holm, r.n)}, ...
            'FontSize', 8, 'FontWeight', 'normal');
        xlabel(ax, 'Disturbance score (gait, Disturbed - Flat)', 'FontSize', 8);
        ylabel(ax, '\Delta AUC_{norm} (Disturbed - Flat)', 'FontSize', 8);
    end
end
lgd = legend(ax, cellstr(display_label(ageOrder, C)), 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 7);
lgd.Layout.Tile = 'south';
title(tl, {'Coherence change vs gait disturbance, one point per participant (exploratory)', ...
    'Line: unadjusted fit. Dashed: median score (responder split).'}, 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'EX2_DCOH_VS_DISTURBANCE.png'), 'Resolution', 200);
close(f);
fprintf('ex2 done: %s\n', outDir);

%% ---------------------------------------------------------------------------
function x = delta(Ts, v, d)
% Change of variable v for one participant (rows = conditions): Disturbed - Flat
% = mean(Medium, High) - Flat (all three needed), or High - Flat.
    val = @(c) Ts.(v)(Ts.condition == c);
    f = val("Flat"); m = val("Medium"); h = val("High");
    x = NaN;
    if numel(f) ~= 1 || ~isfinite(f), return; end
    if d == "Disturbed - Flat"
        if numel(m) == 1 && numel(h) == 1 && isfinite(m) && isfinite(h), x = (m + h) / 2 - f; end
    elseif numel(h) == 1 && isfinite(h)
        x = h - f;
    end
end

function c = col(d, v)
    c = "d_" + v + "__" + tag(d);
end

function t = tag(d)
    t = replace(lower(d), [" - ", " "], ["_minus_", "_"]);
end
