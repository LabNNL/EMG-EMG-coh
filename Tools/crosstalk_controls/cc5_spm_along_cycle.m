% CC5_SPM_ALONG_CYCLE  SPM / SnPM of coherence along the gait cycle,
% restricted to the co-active part of the POI (read-only).
%
% Where along the cycle do the age and surface effects lie, looking only at
% instants where both muscles are active? Uses the per-signal profiles saved
% by cc4 (stage g coherence integrated over the band at each of the 1000
% points of the normalised cycle; exact, see cc4) and the burst probabilities
% of the same 10 cycles.
%
% Domain (fixed before testing, the same for everyone): the common active
% window of cc4, i.e. POI instants where at least half of all legs of the
% pair x band have both muscles in a burst in at least half of their cycles.
% Segments shorter than 20 points (2 % of the cycle) are dropped. A segment
% that runs across 100 % -> 0 % is kept whole, in gait order.
%
% Data: legs averaged within subject x surface (as stage h).
% Tests per pair x band, alpha = 0.05:
%   1. Age group x surface, surface repeated (anova2onerm, as the stage h
%      spectrum SPM), on participants with all three surfaces.
%   2. Continuous age: regression of each participant's mean curve (over
%      surfaces) on age in years; every participant.
%   Each test is run (a) parametric SPM with the domain as ROI (spm1d 'roi';
%   the correction covers the ROI only) and (b) SnPM on each segment
%   separately (spm1d has no ROI for SnPM; segments are never glued
%   together), 1000 permutations, seed 0, Bonferroni over the segments.
%
% Reads   Results/crosstalk_controls/cc4_active_only_auc/CC4_PROFILES.mat (run cc4 first)
%         Results/bands_<set>/h_coherence_stats_pair_phase_main/tables/T_subject_after_leg_average.csv
% Writes  Results/crosstalk_controls/cc5_spm_along_cycle/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(here); addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg('coherence_metric', "poi");   % checks of the whole-POI results
outDir = fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc5_spm_along_cycle');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 'cc5.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('cc5_spm_along_cycle  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

alpha = 0.05; nIter = 1000; seed = 0; minSeg = 20;
L = load(fullfile(C.paths.results_dir, 'crosstalk_controls', 'cc4_active_only_auc', 'CC4_PROFILES.mat'));
R = L.R; A = L.A; P1 = L.P1; P2 = L.P2; tp = L.tp; nT = numel(tp);
TS = readtable(fullfile(C.h_stats.io.tables_dir, 'T_subject_after_leg_average.csv'), 'TextType', 'string');
[~, ia] = unique(TS.subject); ageYears = containers.Map(cellstr(TS.subject(ia)), num2cell(TS.AgeYears(ia)));
bands = reshape(string(C.shared_wavelet.band_names), 1, []);
pairs = reshape(string(C.h_stats.analysis.pairs_to_analyze), 1, []);
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
condOrder = reshape(string(C.plotting.condition_order), 1, []);
fprintf('alpha %.2f | SnPM %d permutations, seed %d | segments >= %d points\n', alpha, nIter, seed, minSeg);

CL = {}; INFO = {}; PLOT = struct();
for b = bands
    for p = pairs
        sel = R.band == b & R.pair_name == p;
        poi = local_win(tp, C.physio.phase_windows_pct.(p));
        win = poi & mean(P1(sel, :) >= 0.5 & P2(sel, :) >= 0.5, 1) >= 0.5;
        segs = local_segments(win, minSeg);
        roi = false(1, nT); for k = 1:numel(segs), roi(segs{k}) = true; end
        segTxt = strjoin(cellfun(@(s) sprintf('%.0f-%.0f%%', tp(s(1)), tp(s(end))), segs, 'UniformOutput', false), ', ');
        fprintf('\n=== %s %s: domain %s (%d points)\n', b, p, segTxt, sum(roi));

        % legs averaged within subject x surface
        Rs = R(sel, :); As = A(sel, :);
        key = Rs.subject + "|" + Rs.condition;
        [g, gk] = findgroups(key);
        Y = zeros(max(g), nT);
        for k = 1:max(g), Y(k, :) = mean(As(g == k, :), 1, 'omitnan'); end
        parts = split(gk, "|"); subj = parts(:, 1); cond = parts(:, 2);
        [~, ii] = ismember(subj, Rs.subject); grp = Rs.age_group(ii);

        % 1. age group x surface on complete cases
        nc = arrayfun(@(s) numel(unique(cond(subj == s))), subj);
        cc = nc == numel(condOrder);
        [~, Ai] = ismember(grp(cc), ageOrder); [~, Bi] = ismember(cond(cc), condOrder);
        [~, ~, Si] = unique(subj(cc));
        Ycc = Y(cc, :);
        effNames = ["age group", "surface", "age group x surface"];
        spm = spm1d.stats.anova2onerm(Ycc, Ai, Bi, Si, 'roi', roi);
        spmi = spm.inference(alpha);
        for e = 1:3
            CL = local_add_clusters(CL, spmi.SPMs{e}, b, p, "SPM, ROI", "group x surface", effNames(e), 1:nT, tp, alpha, numel(unique(subj(cc))));
        end
        for k = 1:numel(segs)
            rng(seed, 'twister');
            snpm = spm1d.stats.nonparam.anova2onerm(Ycc(:, segs{k}), Ai, Bi, Si);
            snpmi = snpm.inference(alpha / numel(segs), 'iterations', nIter);
            for e = 1:3
                CL = local_add_clusters(CL, snpmi.SPMs{e}, b, p, "SnPM, segment " + k, "group x surface", effNames(e), segs{k}, tp, alpha / numel(segs), numel(unique(subj(cc))));
            end
        end

        % 2. continuous age on each participant's mean curve
        [us, ~, j] = unique(subj);
        Ym = zeros(numel(us), nT);
        for k = 1:numel(us), Ym(k, :) = mean(Y(j == k, :), 1, 'omitnan'); end
        x = cellfun(@(s) ageYears(s), cellstr(us));
        spm = spm1d.stats.regress(Ym, x, 'roi', roi);
        spmi = spm.inference(alpha, 'two_tailed', true);
        CL = local_add_clusters(CL, spmi, b, p, "SPM, ROI", "continuous age", "age (regression)", 1:nT, tp, alpha, numel(us));
        for k = 1:numel(segs)
            rng(seed, 'twister');
            snpm = spm1d.stats.nonparam.regress(Ym(:, segs{k}), x);
            snpmi = snpm.inference(alpha / numel(segs), 'two_tailed', true, 'iterations', nIter);
            CL = local_add_clusters(CL, snpmi, b, p, "SnPM, segment " + k, "continuous age", "age (regression)", segs{k}, tp, alpha / numel(segs), numel(us));
        end

        INFO(end+1, :) = {b, p, string(segTxt), sum(roi), numel(unique(subj(cc))), numel(us)}; %#ok<AGROW>
        PLOT.(b).(p) = struct('Y', Y, 'subj', subj, 'cond', cond, 'grp', grp, 'roi', roi, 'win', win, 'poi', poi);
    end
end

T = cell2table(CL, 'VariableNames', {'band', 'pair', 'method', 'design', 'effect', 'n_subjects', 'alpha_used', ...
    'h0_rejected', 'cluster_start_pct', 'cluster_end_pct', 'cluster_extent_pct', 'cluster_p', 'direction'});
writetable(T, fullfile(outDir, 'CC5_SPM_CLUSTERS.csv'));
I = cell2table(INFO, 'VariableNames', {'band', 'pair', 'domain', 'n_points', 'n_subjects_complete_surfaces', 'n_subjects_regression'});
writetable(I, fullfile(outDir, 'CC5_DOMAINS.csv'));
fprintf('\n== Domains ==\n'); disp(I);
fprintf('\n== Significant clusters (h0 rejected) ==\n');
disp(T(T.h0_rejected, :));
fprintf('\n== Tests without a significant cluster ==\n');
U = unique(T(:, {'band', 'pair', 'method', 'design', 'effect'}), 'rows');
U.any_cluster = arrayfun(@(k) any(T.h0_rejected & T.band == U.band(k) & T.pair == U.pair(k) & T.method == U.method(k) & ...
    T.design == U.design(k) & T.effect == U.effect(k)), (1:height(U))');
disp(U(~U.any_cluster, :));

%% Figures: mean curves by age group and by surface, domain shaded, clusters as bars
St = vc_style();
condCol = St.cond_cols;   % project reds, Flat -> High
for what = ["age", "surface"]
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1400 820]);
    tl = tiledlayout(f, numel(pairs), numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
    for ip = 1:numel(pairs)
        for ib = 1:numel(bands)
            Q = PLOT.(bands(ib)).(pairs(ip));
            ax = nexttile(tl); hold(ax, 'on');
            yl = [0.04 0.38];
            local_shade(ax, tp, Q.poi & ~Q.roi, yl, St.window_rest);
            local_shade(ax, tp, Q.roi, yl, St.window);
            if what == "age"
                levels = ageOrder; lab = ["Jeunes enfants", "Enfants", "Adolescents", "Adultes"]; cols = St.age_cols;
                [us, ~, j] = unique(Q.subj); Ym = zeros(numel(us), nT);
                for k = 1:numel(us), Ym(k, :) = mean(Q.Y(j == k, :), 1, 'omitnan'); end
                [~, ii] = ismember(us, Q.subj); gv = Q.grp(ii); Yuse = Ym;
            else
                levels = condOrder; lab = condOrder; cols = condCol; gv = Q.cond; Yuse = Q.Y;
            end
            hh = gobjects(1, numel(levels));
            for k = 1:numel(levels)
                yk = Yuse(gv == levels(k), :);
                m = mean(yk, 1, 'omitnan'); se = std(yk, 0, 1, 'omitnan') ./ sqrt(size(yk, 1));
                fill(ax, [tp fliplr(tp)], [m + se, fliplr(m - se)], cols(k, :), 'FaceAlpha', 0.15, 'EdgeColor', 'none', 'HandleVisibility', 'off');
                hh(k) = plot(ax, tp, m, '-', 'Color', cols(k, :), 'LineWidth', 1.5);
            end
            yline(ax, 0.1, ':', '1/N', 'Color', St.ink, 'HandleVisibility', 'off');
            % cluster bars
            if what == "age"
                rowsDef = {"group x surface", "age group", "Groupes d'âge"; "continuous age", "age (regression)", "Âge continu"};
            else
                rowsDef = {"group x surface", "surface", "Surface"; "group x surface", "age group x surface", "Âge × surface"};
            end
            for r = 1:size(rowsDef, 1)
                for mth = ["SPM", "SnPM"]
                    yb = yl(1) + 0.014 * (2 * (r - 1) + (mth == "SnPM")) + 0.007;
                    sel = T.h0_rejected & T.band == bands(ib) & T.pair == pairs(ip) & T.design == rowsDef{r, 1} & ...
                          T.effect == rowsDef{r, 2} & startsWith(T.method, mth);
                    for q = find(sel)'
                        if mth == "SPM", lw = 4; colb = [0.1 0.1 0.1]; else, lw = 1.8; colb = [0.45 0.45 0.45]; end
                        local_bar(ax, T.cluster_start_pct(q), T.cluster_end_pct(q), yb, colb, lw);
                    end
                end
                text(ax, 100.5, yl(1) + 0.014 * (2 * (r - 1)) + 0.014, rowsDef{r, 3}, 'FontSize', 7, 'Color', St.ink);
            end
            xlim(ax, [0 112]); ylim(ax, yl); ax.YGrid = 'on'; ax.GridColor = St.grid; set(ax, 'XColor', St.ink, 'YColor', St.ink, 'XTick', 0:10:100);
            title(ax, sprintf('%s %s', strrep(pairs(ip), '_', '–'), bands(ib)), 'FontWeight', 'normal', 'Color', St.ink);
            xlabel(ax, '% du cycle (gris : domaine testé = POI co-actif ; gris clair : reste du POI)');
            ylabel(ax, 'Cohérence (AUC_{norm} instantanée)');
            if ip == 1 && ib == 1, legend(hh, lab, 'Location', 'northwest', 'Box', 'off', 'FontSize', 8); end
        end
    end
    tl.Title.String = 'Barres en bas : clusters significatifs (épais = SPM avec ROI ; fin = SnPM par segment, Bonferroni)';
    tl.Title.FontSize = 10; tl.Title.Color = St.ink;
    exportgraphics(f, fullfile(outDir, "CC5_SPM_BY_" + upper(what) + ".png"), 'Resolution', 140);
    close(f);
end

fprintf('\nDone. Outputs in %s\n', outDir);
diary off

%% Local functions
function CL = local_add_clusters(CL, si, b, p, method, design, effect, idx, tp, a, n)
% One row per supra-threshold cluster (or one empty row when none).
    rej = logical(si.h0reject);
    cl = si.clusters;
    if ~rej || isempty(cl)
        CL(end+1, :) = {b, p, method, design, effect, n, a, false, NaN, NaN, NaN, NaN, ""};
        return;
    end
    for i = 1:numel(cl)
        c = cl{i};
        ep = c.endpoints;
        % spm1d endpoints are 0-based node coordinates: node e is idx(e + 1)
        i1 = max(1, min(numel(idx), ceil(ep(1)) + 1));
        i2 = max(1, min(numel(idx), floor(ep(2)) + 1));
        if i2 < i1, i2 = i1; end
        z = si.z(i1:i2); z = z(isfinite(z));
        dir = "";
        if ~isempty(z) && isprop(si, 'STAT') && ismember(si.STAT, ["T"]), dir = string(sign(mean(z))).replace(["1", "-1"], ["+", "-"]); end
        CL(end+1, :) = {b, p, method, design, effect, n, a, true, tp(idx(i1)), tp(idx(i2)), 100 * (i2 - i1 + 1) / numel(tp), get_cluster_p(cl, i), dir}; %#ok<AGROW>
    end
end

function segs = local_segments(m, minLen)
% Contiguous runs of m in gait order; a run touching 100 % and one touching 0 % are joined.
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1;
    runs = arrayfun(@(k) st(k):en(k), 1:numel(st), 'UniformOutput', false);
    if numel(runs) >= 2 && runs{1}(1) == 1 && runs{end}(end) == numel(m)
        runs{1} = [runs{end}, runs{1}]; runs(end) = [];
    end
    segs = runs(cellfun(@numel, runs) >= minLen);
end

function in = local_win(tp, Wp)
    if Wp.start_pct <= Wp.end_pct, in = tp >= Wp.start_pct & tp <= Wp.end_pct;
    else, in = tp >= Wp.start_pct | tp <= Wp.end_pct; end
end

function local_shade(ax, tp, m, yl, col)
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1;
    for k = 1:numel(st), patch(ax, tp([st(k) en(k) en(k) st(k)]), yl([1 1 2 2]), col, 'EdgeColor', 'none', 'HandleVisibility', 'off'); end
end

function local_bar(ax, x1, x2, y, col, lw)
    if x2 >= x1
        plot(ax, [x1 x2], [y y], '-', 'Color', col, 'LineWidth', lw, 'HandleVisibility', 'off');
    else   % wraps across 100 % -> 0 %
        plot(ax, [x1 100], [y y], '-', 'Color', col, 'LineWidth', lw, 'HandleVisibility', 'off');
        plot(ax, [0 x2], [y y], '-', 'Color', col, 'LineWidth', lw, 'HandleVisibility', 'off');
    end
end
