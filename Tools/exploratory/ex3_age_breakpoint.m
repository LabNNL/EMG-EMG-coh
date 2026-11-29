% EX3_AGE_BREAKPOINT  Exploratory (post hoc, read-only): where does the age
% change in coherence level off? A data-estimated breakpoint instead of the
% pre-made age groups.
%
% Per pair x band, on the stage h subject table (legs averaged), ML fits with
% effects coding (fit_h_lme with fit_method 'ML'), age in years:
%   linear     AUC ~ age + condition + (1|subject)
%   segmented  AUC ~ age + max(age - bp, 0) + condition + (1|subject)
% bp is chosen by profile likelihood over a 0.25-year bpGrid, keeping at least
% min_side participants on each side. AIC counts bp as a parameter. log(age)
% and quadratic age are refitted here only for their AIC (their tests are in
% stage h, SENSITIVITY_CONTINUOUS_AGE.csv). The age x condition interaction is
% left out: it is not significant in any primary model.
%
% Uncertainty, on participant means over surfaces (one row per participant,
% ordinary least squares, the same bpGrid; 1000 LMM grids would be too slow):
%   - breakpoint CI: participant bootstrap (n_boot resamples, seeded);
%   - is there a breakpoint at all: sup-F test of segmented vs linear, p from
%     a residual bootstrap under the linear model (the usual F/LR test is not
%     valid because bp does not exist under the null).
%
% Reads   Results/bands_<set>/h_coherence_stats_pair_phase_main<suffix>/tables/T_subject_after_leg_average.csv
% Writes  Results/exploratory/ex3_age_breakpoint/
%           EX3_BREAKPOINT.csv     per pair x band: bp, CI, slopes before/after, AIC, sup-F p
%           EX3_PROFILE.csv        profile deviance over the bpGrid
%           EX3_BREAKPOINT_FITS.png, EX3_PROFILE.png

here = fileparts(mfilename('fullpath')); root = fullfile(here, '..', '..');
run(fullfile(root, 'startup.m')); addpath(fullfile(root, 'Tools', 'validity_checks'));
C = config_emg();
HC = C.h_stats;
HCml = HC; HCml.lme.fit_method = 'ML';
St = vc_style();
outDir = fullfile(root, 'Results', 'exploratory', 'ex3_age_breakpoint');
if ~isfolder(outDir), mkdir(outDir); end

pairs = string(HC.analysis.pairs_to_analyze);
bands = string(C.shared_wavelet.band_names);
ageOrder = string(C.plotting.age_order);
bpGrid = 5:0.25:25;          % candidate breakpoints (years)
min_side = 8;              % participants required on each side of bp
n_boot = 1000;
seed = 1;

T = readtable(fullfile(HC.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
T.subject = categorical(T.subject);
T.condition = categorical(T.condition, C.plotting.condition_order, C.plotting.condition_order, 'Ordinal', true);

% age-group boundaries actually present in the data (midpoint between groups)
[~, ia] = unique(T.subject);
ageS = T.AgeYears(ia); grpS = T.age_group(ia);
bounds = arrayfun(@(k) mean([max(ageS(grpS == ageOrder(k))), min(ageS(grpS == ageOrder(k + 1)))]), 1:numel(ageOrder) - 1);

rows = {}; prof = {}; FITS = struct();
rng(seed);
for p = pairs
    for b = bands
        dv = char(b + "_AUC_norm");
        Tm = T(T.pair_name == p & ~isnan(T.(dv)) & ~isnan(T.AgeYears), :);
        Tm.condition = removecats(Tm.condition); Tm.subject = removecats(Tm.subject);
        Tm.y = Tm.(dv); Tm.age = Tm.AgeYears; Tm.logage = log(Tm.age); Tm.age2 = Tm.age.^2;

        % ---------- LMM: linear, log, quadratic, segmented (profile over bp) ----------
        mLin  = fit_h_lme(Tm, 'y ~ age + condition + (1|subject)', HCml);
        mLog  = fit_h_lme(Tm, 'y ~ logage + condition + (1|subject)', HCml);
        mQuad = fit_h_lme(Tm, 'y ~ age + age2 + condition + (1|subject)', HCml);
        [~, iu] = unique(Tm.subject); ageU = Tm.age(iu);
        ok = arrayfun(@(g) sum(ageU <= g) >= min_side && sum(ageU > g) >= min_side, bpGrid);
        dev = nan(size(bpGrid));
        for ig = find(ok)
            Tm.h = max(Tm.age - bpGrid(ig), 0);
            m = fit_h_lme(Tm, 'y ~ age + h + condition + (1|subject)', HCml);
            dev(ig) = -2 * m.LogLikelihood;
        end
        [devMin, ib] = min(dev);
        bp = bpGrid(ib);
        Tm.h = max(Tm.age - bp, 0);
        mSeg = fit_h_lme(Tm, 'y ~ age + h + condition + (1|subject)', HCml);
        aicSeg = mSeg.ModelCriterion.AIC + 2;            % + bp
        fe = @(m, n) m.Coefficients.Estimate(string(m.CoefficientNames) == n);
        slopeBefore = fe(mSeg, "age"); slopeAfter = slopeBefore + fe(mSeg, "h");
        [~, ~, FE] = fixedEffects(mSeg, 'DFMethod', 'satterthwaite');
        seSlopeBefore = FE.SE(string(FE.Name) == "age");
        cv = mSeg.CoefficientCovariance; k1 = string(mSeg.CoefficientNames) == "age"; k2 = string(mSeg.CoefficientNames) == "h";
        seSlopeAfter = sqrt(cv(k1, k1) + cv(k2, k2) + 2 * cv(k1, k2));
        prof = [prof; num2cell(repmat([p, b], numel(bpGrid), 1)), num2cell(bpGrid(:)), num2cell(dev(:) - devMin)]; %#ok<AGROW>

        % ---------- participant means: bootstrap CI of bp, sup-F test ----------
        S = groupsummary(Tm, 'subject', 'mean', {'y', 'age'});
        y = S.mean_y; a = S.mean_age; n = numel(y);
        [bpOls, rssSeg, rssLin] = ols_breakpoint(y, a, bpGrid, min_side);
        Fobs = (rssLin - rssSeg) / (rssSeg / (n - 4));
        bpBoot = nan(n_boot, 1);
        for r = 1:n_boot
            i = randi(n, n, 1);
            bpBoot(r) = ols_breakpoint(y(i), a(i), bpGrid, min_side);
        end
        X = [ones(n, 1) a]; beta = X \ y; res = y - X * beta;
        Fnull = nan(n_boot, 1);
        for r = 1:n_boot
            ys = X * beta + res(randi(n, n, 1));
            [~, rs, rl] = ols_breakpoint(ys, a, bpGrid, min_side);
            Fnull(r) = (rl - rs) / (rs / (n - 4));
        end
        pSupF = (1 + sum(Fnull >= Fobs)) / (1 + n_boot);
        okg = bpGrid(ok);
        atEdge = mean(bpBoot <= okg(1) | bpBoot >= okg(end));

        rows(end+1, :) = {p, b, height(Tm), n, bp, slopeBefore, seSlopeBefore, slopeAfter, seSlopeAfter, ...
            bpOls, prctile(bpBoot, 2.5), prctile(bpBoot, 97.5), atEdge, Fobs, pSupF, ...
            mLin.ModelCriterion.AIC, aicSeg, mLog.ModelCriterion.AIC, mQuad.ModelCriterion.AIC, ...
            aicSeg - mLin.ModelCriterion.AIC, okg(1), okg(end)}; %#ok<SAGROW>
        [~, loc] = ismember(S.subject, T.subject(ia));
        FITS.(char(p + "_" + b)) = struct('mLin', mLin, 'mSeg', mSeg, 'bp', bp, 'S', S, 'bpBoot', bpBoot, 'dev', dev - devMin, ...
            'grpS', grpS(loc));
        fprintf('%s %s: bp = %.2f y (LMM), %.2f y (OLS), sup-F p = %.3f\n', p, b, bp, bpOls, pSupF);
    end
end

OUT = cell2table(rows, 'VariableNames', {'pair_name', 'band', 'n_rows', 'n_subjects', 'bp_years', ...
    'slope_before_per_year', 'se_slope_before', 'slope_after_per_year', 'se_slope_after', ...
    'bp_years_participant_means', 'bp_boot_ci_low', 'bp_boot_ci_high', 'share_boot_bp_at_grid_edge', ...
    'supF', 'p_breakpoint_supF', 'aic_linear', 'aic_segmented', 'aic_log', 'aic_quadratic', ...
    'delta_aic_segmented_minus_linear', 'grid_min_used', 'grid_max_used'});
OUT.age_group_boundaries_years = repmat(string(strjoin(compose('%.1f', bounds), ' / ')), height(OUT), 1);
PROF = cell2table(prof, 'VariableNames', {'pair_name', 'band', 'bp_years', 'delta_deviance'});
writetable(OUT, fullfile(outDir, 'EX3_BREAKPOINT.csv'));
writetable(PROF, fullfile(outDir, 'EX3_PROFILE.csv'));
disp(OUT(:, {'pair_name', 'band', 'bp_years', 'slope_before_per_year', 'slope_after_per_year', 'bp_boot_ci_low', 'bp_boot_ci_high', ...
    'share_boot_bp_at_grid_edge', 'p_breakpoint_supF', 'aic_linear', 'aic_segmented', 'aic_log', 'aic_quadratic'}));
fprintf('Age-group boundaries in the data: %s years\n', strjoin(compose('%.1f', bounds), ', '));

%% Figures
ages = linspace(min(T.AgeYears), max(T.AgeYears), 200)';
f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 13]);
tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
for p = pairs
    for b = bands
        F = FITS.(char(p + "_" + b)); r = OUT(OUT.pair_name == p & OUT.band == b, :);
        ax = nexttile(tl); hold(ax, 'on');
        for k = 1:numel(bounds), xline(ax, bounds(k), '-', 'Color', St.grid, 'LineWidth', 1); end
        hS = gobjects(1, numel(ageOrder));
        for ig = 1:numel(ageOrder)
            m = F.grpS == ageOrder(ig);
            hS(ig) = scatter(ax, F.S.mean_age(m), F.S.mean_y(m), 18, St.age_cols(ig, :), 'filled', St.age_markers{ig}, 'MarkerEdgeColor', St.ink);
        end
        % fixed effects at the average condition (effects coding: condition terms sum to zero)
        bl = F.mLin.Coefficients.Estimate; nl = string(F.mLin.CoefficientNames);
        bs = F.mSeg.Coefficients.Estimate; ns = string(F.mSeg.CoefficientNames);
        plot(ax, ages, bl(nl == "(Intercept)") + bl(nl == "age") * ages, '--', 'Color', St.ink, 'LineWidth', 1);
        plot(ax, ages, bs(ns == "(Intercept)") + bs(ns == "age") * ages + bs(ns == "h") * max(ages - F.bp, 0), '-', ...
            'Color', St.cond_cols(3, :), 'LineWidth', 1.6);
        yl = ylim(ax);
        patch(ax, [r.bp_boot_ci_low r.bp_boot_ci_high r.bp_boot_ci_high r.bp_boot_ci_low], yl([1 1 2 2]), St.cond_cols(1, :), ...
            'FaceAlpha', 0.25, 'EdgeColor', 'none');
        xline(ax, F.bp, ':', 'Color', St.cond_cols(3, :), 'LineWidth', 1);
        ylim(ax, yl);
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridColor = St.grid;
        title(ax, {sprintf('%s | %s', strrep(p, '_', '–'), b), ...
            sprintf('bp %.1f y [%.1f, %.1f]; breakpoint p = %.3f; \\DeltaAIC vs linear %+.1f', F.bp, r.bp_boot_ci_low, ...
            r.bp_boot_ci_high, r.p_breakpoint_supF, r.delta_aic_segmented_minus_linear)}, 'FontSize', 8, 'FontWeight', 'normal');
        xlabel(ax, 'Age (years)', 'FontSize', 8); ylabel(ax, 'AUC_{norm} (participant mean over surfaces)', 'FontSize', 8);
    end
end
lgd = legend(ax, hS, cellstr(display_label(ageOrder, C)), 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 7);
lgd.Layout.Tile = 'south';
title(tl, {'Where does coherence stop changing with age? (exploratory)', ...
    'Red: segmented fit, dotted line at the breakpoint, shaded: bootstrap 95% CI. Dashed: linear. Grey lines: age-group boundaries.'}, 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'EX3_BREAKPOINT_FITS.png'), 'Resolution', 200);
close(f);

f = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 18 11]);
tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
for p = pairs
    for b = bands
        F = FITS.(char(p + "_" + b));
        ax = nexttile(tl); hold(ax, 'on');
        yyaxis(ax, 'right');
        histogram(ax, F.bpBoot, bpGrid(1) - 0.125:0.5:bpGrid(end) + 0.125, 'FaceColor', St.cond_cols(1, :), 'EdgeColor', 'none', 'FaceAlpha', 0.6);
        ylabel(ax, 'Bootstrap count', 'FontSize', 8); ax.YAxis(2).Color = St.ink;
        yyaxis(ax, 'left');
        plot(ax, bpGrid, F.dev, '-', 'Color', St.cond_cols(3, :), 'LineWidth', 1.4);
        yline(ax, 3.84, ':', 'Color', St.ink);
        ylabel(ax, '\Delta deviance (LMM)', 'FontSize', 8); ax.YAxis(1).Color = St.ink;
        for k = 1:numel(bounds), xline(ax, bounds(k), '-', 'Color', St.grid); end
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off');
        title(ax, sprintf('%s | %s', strrep(p, '_', '–'), b), 'FontSize', 9, 'FontWeight', 'normal');
        xlabel(ax, 'Breakpoint (years)', 'FontSize', 8);
    end
end
title(tl, {'Profile of the breakpoint: deviance above its minimum (line) and bootstrap breakpoints (bars)', ...
    'Dotted: 3.84 (approximate 95% profile interval). Grey: age-group boundaries.'}, 'FontSize', 9);
exportgraphics(f, fullfile(outDir, 'EX3_PROFILE.png'), 'Resolution', 200);
close(f);
fprintf('ex3 done: %s\n', outDir);

%% ---------------------------------------------------------------------------
function [bp, rssSeg, rssLin] = ols_breakpoint(y, a, bpGrid, min_side)
% Least-squares breakpoint of y ~ a + max(a - bp, 0) over the bpGrid (at least
% min_side points on each side); RSS of the best segmented and of the linear fit.
    n = numel(y);
    X0 = [ones(n, 1) a];
    rssLin = sum((y - X0 * (X0 \ y)).^2);
    rss = inf(size(bpGrid));
    for ig = 1:numel(bpGrid)
        if sum(a <= bpGrid(ig)) < min_side || sum(a > bpGrid(ig)) < min_side, continue; end
        X = [X0 max(a - bpGrid(ig), 0)];
        rss(ig) = sum((y - X * (X \ y)).^2);
    end
    [rssSeg, ib] = min(rss);
    bp = bpGrid(ib);
end
