% EX1_SURFACE_CONTRASTS  Exploratory (post hoc, read-only): planned surface
% contrasts in the stage h primary model.
%
% Per pair x band, the primary model AUC_norm ~ AgeYears_z * condition + (1|subject)
% (effects coding, REML, Satterthwaite; fit_h_lme) is refitted from the stage h
% subject table and must reproduce CONTINUOUS_AGE_LME_TABLE.csv. Then, at the
% mean age (AgeYears_z = 0):
%   Disturbed - Flat   mean(Medium, High) - Flat
%   High - Flat, Medium - Flat, High - Medium
% (A linear trend Flat -> Medium -> High is not added: with three equally
% spaced levels its weights (-1, 0, 1) are exactly High - Flat.)
% Holm within each contrast across the pair x band models. The same contrasts
% are evaluated at the age tertile medians (descriptive: the interaction is
% not significant in any model), and Disturbed - Flat is drawn along age.
%
% These tests were chosen after seeing the 3-level omnibus (TA Gamma surface
% p_Holm 0.058), so they are exploratory and outside the primary Holm family.
%
% Reads   Results/bands_<set>/h_coherence_stats_pair_phase_main<suffix>/tables/
%           T_subject_after_leg_average.csv, CONTINUOUS_AGE_LME_TABLE.csv
% Writes  Results/exploratory/ex1_surface_contrasts/
%           EX1_SURFACE_CONTRASTS.csv            contrasts at the mean age
%           EX1_SURFACE_CONTRASTS_BY_AGE.csv     the same at the age tertile medians
%           EX1_REPRODUCTION_CHECK.csv           refit vs the stage h table
%           EX1_SURFACE_CONTRASTS.png, EX1_DISTURBED_ALONG_AGE.png

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root, 'startup.m')); addpath(fullfile(root, 'Tools', 'validity_checks'));
C = config_emg();
HC = C.h_stats;
St = vc_style();
outDir = fullfile(root, 'Results', 'exploratory', 'ex1_surface_contrasts');
if ~isfolder(outDir), mkdir(outDir); end

pairs = string(HC.analysis.pairs_to_analyze);
bands = string(C.shared_wavelet.band_names);
conds = string(C.plotting.condition_order);          % Flat, Medium, High
assert(isequal(conds, ["Flat", "Medium", "High"]), 'ex1 expects the conditions Flat, Medium, High.');

%% 1. Stage h subject table, with the same categoricals as h_build_tables
T = readtable(fullfile(HC.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
T.subject   = categorical(T.subject);
T.condition = categorical(T.condition, C.plotting.condition_order, C.plotting.condition_order, 'Ordinal', true);
T.pair_name = categorical(T.pair_name, HC.analysis.pairs_to_analyze, HC.analysis.pairs_to_analyze, 'Ordinal', true);
REF = readtable(fullfile(HC.io.tables_dir, 'CONTINUOUS_AGE_LME_TABLE.csv'), 'TextType', 'string');

[~, ia] = unique(T.subject);
ageYears = T.AgeYears(ia); ageZ = T.AgeYears_z(ia);
zPerYear = polyfit(ageYears, ageZ, 1);                % AgeYears_z = a * years + b
tert = quantile(ageYears, [1/3 2/3]);
tertMed = [median(ageYears(ageYears <= tert(1))), median(ageYears(ageYears > tert(1) & ageYears <= tert(2))), median(ageYears(ageYears > tert(2)))];
tertLab = [sprintf("young (<= %.1f y)", tert(1)), sprintf("middle (%.1f-%.1f y)", tert(1), tert(2)), ...
    sprintf("old (> %.1f y)", tert(2))];

% contrast weights over the cell means (Flat, Medium, High)
CW = struct('name', {"Disturbed - Flat", "High - Flat", "Medium - Flat", "High - Medium"}, ...
    'w', {[-1 0.5 0.5], [-1 0 1], [-1 1 0], [0 -1 1]});

%% 2. Refit, check, contrasts
rows = {}; byAge = {}; chk = {}; MODELS = struct();
for p = pairs
    Tp = T(T.pair_name == p, :);
    Tp.condition = removecats(Tp.condition); Tp.subject = removecats(Tp.subject);
    for b = bands
        dv = char(b + "_AUC_norm");
        Tm = Tp(~isnan(Tp.(dv)) & ~isnan(Tp.AgeYears_z), :);
        lme = fit_h_lme(Tm, sprintf('%s ~ AgeYears_z * condition + (1|subject)', dv), HC);

        % --- reproduction of the stage h primary table ---
        sA = get_lme_term_stats(lme, HC, 'AgeYears_z');
        sC = get_lme_term_stats(lme, HC, 'condition');
        sI = get_lme_term_stats(lme, HC, 'AgeYears_z:condition');
        r = REF(REF.pair_name == p & REF.metric == string(dv), :);
        assert(height(r) == 1, 'No stage h row for %s %s.', p, dv);
        d = abs([sA.estimate - r.est_age_per_sd, sA.p - r.p_age_linear, sC.p - r.p_condition, sI.p - r.p_age_condition]);
        chk(end+1, :) = {p, b, height(Tm), r.n_rows, max(d)}; %#ok<SAGROW>
        assert(height(Tm) == r.n_rows && max(d) <= 1e-9, ...
            'Refit of %s %s does not reproduce the stage h table (max diff %.3g).', p, dv, max(d));

        % --- fixed-effects design row of each condition at a given age: X0 + z * X1 ---
        X = designMatrix(lme, 'Fixed');
        X0 = zeros(3, size(X, 2)); X1 = zeros(3, size(X, 2));
        for ic = 1:3
            k = find(Tm.condition == conds(ic));
            [~, i1] = min(Tm.AgeYears_z(k)); [~, i2] = max(Tm.AgeYears_z(k));
            za = Tm.AgeYears_z(k(i1)); zb = Tm.AgeYears_z(k(i2));
            X1(ic, :) = (X(k(i2), :) - X(k(i1), :)) / (zb - za);
            X0(ic, :) = X(k(i1), :) - za * X1(ic, :);
        end
        cellRow = @(z) X0 + z * X1;                    % 3 x nCoef, rows Flat/Medium/High

        for k = 1:numel(CW)
            s = lme_contrast(lme, CW(k).w * cellRow(0), HC);
            rows(end+1, :) = {p, b, CW(k).name, height(Tm), numel(unique(Tm.subject)), ...
                s.estimate, s.ci_low, s.ci_high, s.df, s.p, s.cohens_d}; %#ok<SAGROW>
            for it = 1:3
                sa = lme_contrast(lme, CW(k).w * cellRow(polyval(zPerYear, tertMed(it))), HC);
                byAge(end+1, :) = {p, b, CW(k).name, tertLab(it), tertMed(it), sa.estimate, sa.ci_low, sa.ci_high, sa.p}; %#ok<SAGROW>
            end
        end
        MODELS.(char(p + "_" + b)) = struct('lme', lme, 'X0', X0, 'X1', X1, 'Tm', Tm, 'dv', dv);
    end
end

CHK = cell2table(chk, 'VariableNames', {'pair_name', 'band', 'n_rows_refit', 'n_rows_stage_h', 'max_abs_diff'});
OUT = cell2table(rows, 'VariableNames', {'pair_name', 'band', 'contrast', 'n_rows', 'n_subjects', ...
    'difference', 'ci_low', 'ci_high', 'df', 'p', 'cohens_d'});
OUT.p_holm = nan(height(OUT), 1);
for k = 1:numel(CW)
    m = OUT.contrast == CW(k).name;
    s = apply_pairwise_p_correction(struct('p', num2cell(OUT.p(m))), 'holm');
    OUT.p_holm(m) = [s.p]';
end
OUT.holm_family = repmat("this contrast across the " + numel(pairs) * numel(bands) + " pair x band models", height(OUT), 1);
BYAGE = cell2table(byAge, 'VariableNames', {'pair_name', 'band', 'contrast', 'age_tertile', 'age_years', ...
    'difference', 'ci_low', 'ci_high', 'p_uncorrected'});

writetable(CHK, fullfile(outDir, 'EX1_REPRODUCTION_CHECK.csv'));
writetable(OUT, fullfile(outDir, 'EX1_SURFACE_CONTRASTS.csv'));
writetable(BYAGE, fullfile(outDir, 'EX1_SURFACE_CONTRASTS_BY_AGE.csv'));
disp(CHK);
disp(OUT(:, {'pair_name', 'band', 'contrast', 'difference', 'ci_low', 'ci_high', 'p', 'p_holm', 'cohens_d'}));

%% 3. Figure: contrasts at the mean age
f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 12]);
tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
nK = numel(CW);
for p = pairs
    for b = bands
        ax = nexttile(tl); hold(ax, 'on');
        R = OUT(OUT.pair_name == p & OUT.band == b, :);
        for k = 1:nK
            y = nK + 1 - k;
            col = St.ink; if R.p_holm(k) < 0.05, col = St.cond_cols(3, :); end
            plot(ax, [R.ci_low(k) R.ci_high(k)], [y y], '-', 'Color', col, 'LineWidth', 1.2);
            plot(ax, R.difference(k), y, 'o', 'Color', col, 'MarkerFaceColor', col, 'MarkerSize', 4);
            text(ax, max(OUT.ci_high) + 0.05 * range([OUT.ci_low; OUT.ci_high]), y, fmt_p(R.p_holm(k)), ...
                'FontSize', 7, 'VerticalAlignment', 'middle', 'Clipping', 'off');
        end
        xline(ax, 0, ':', 'Color', St.ink);
        set(ax, 'YTick', 1:nK, 'YTickLabel', fliplr([CW.name]), 'FontSize', 8, 'TickDir', 'out', 'Box', 'off');
        xlim(ax, [min(OUT.ci_low), max(OUT.ci_high) + 0.35 * range([OUT.ci_low; OUT.ci_high])]);
        ylim(ax, [0.5 nK + 0.5]); grid(ax, 'on'); ax.GridColor = St.grid; ax.YGrid = 'off';
        title(ax, sprintf('%s | %s', strrep(p, '_', '–'), b), 'FontSize', 9, 'FontWeight', 'normal');
        xlabel(ax, '\Delta AUC_{norm} at mean age (95% CI)', 'FontSize', 8);
    end
end
title(tl, {'Exploratory surface contrasts in the primary model (p_{Holm} per contrast across the 4 models)', ...
    'Red: p_{Holm} < 0.05. Chosen after the omnibus test: post hoc.'}, 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'EX1_SURFACE_CONTRASTS.png'), 'Resolution', 200);
close(f);

%% 4. Figure: Disturbed - Flat along age (model-based, with 95% CI)
yrs = linspace(min(ageYears), max(ageYears), 100);
f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 11]);
tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
for p = pairs
    for b = bands
        M = MODELS.(char(p + "_" + b));
        est = nan(size(yrs)); lo = est; hi = est;
        for i = 1:numel(yrs)
            z = polyval(zPerYear, yrs(i));
            s = lme_contrast(M.lme, CW(1).w * (M.X0 + z * M.X1), HC);
            est(i) = s.estimate; lo(i) = s.ci_low; hi(i) = s.ci_high;
        end
        ax = nexttile(tl); hold(ax, 'on');
        fill(ax, [yrs fliplr(yrs)], [lo fliplr(hi)], St.window, 'EdgeColor', 'none');
        plot(ax, yrs, est, '-', 'Color', St.cond_cols(3, :), 'LineWidth', 1.5);
        yline(ax, 0, ':', 'Color', St.ink);
        xline(ax, tert, '--', 'Color', St.grid);
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridColor = St.grid;
        title(ax, sprintf('%s | %s', strrep(p, '_', '–'), b), 'FontSize', 9, 'FontWeight', 'normal');
        xlabel(ax, 'Age (years)', 'FontSize', 8); ylabel(ax, 'Disturbed - Flat (\Delta AUC_{norm})', 'FontSize', 8);
    end
end
title(tl, {'Disturbed (mean of Medium, High) minus Flat, from the primary model, along age (95% CI)', ...
    'Dashed: age tertiles. Descriptive: no age x surface interaction is significant.'}, 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'EX1_DISTURBED_ALONG_AGE.png'), 'Resolution', 200);
close(f);
fprintf('ex1 done: %s\n', outDir);

function s = fmt_p(p)
    if p >= 0.001, s = sprintf('p_{Holm} = %.3f', p); else, s = sprintf('p_{Holm} = %.1e', p); end
end
