function h_cycle_profile_spm(C, HC, T_subj)
% H_CYCLE_PROFILE_SPM  Coherence along the gait cycle, over the co-active
% window, per age group and surface, with SPM / SnPM (HC.cycle_profile).
%
% For every analysed signal of each band-specific dataset (the 10 equalized
% cycles of the statistics), the stage g coherence map is integrated over the
% band at each of the n_interp_time points of the cycle:
%   a(t) = trapz over the band of coh(f, t) / bandwidth,
% so that mean(a) over the co-active POI instants is the AUC_norm of the
% statistics (checked against T_row). Legs are averaged within subject x
% surface. The burst probabilities stored by stage g (R.POI.gating) give the
% share of legs whose two muscles are co-active at each instant.
%
% Domain: the common co-active window (POI instants where >= common_threshold
% of all legs are co-active), the same instants for everyone; segments shorter
% than min_segment_points are dropped; a segment across 100 % -> 0 % is kept
% whole, in gait order.
% Tests per pair x band:
%   age in years: regression of each participant's mean curve (over surfaces);
%   age group x surface: anova2onerm on participants with all surfaces.
% SnPM on each segment (Bonferroni over the segments) is drawn on the figures;
% parametric SPM with the window as ROI is in the table too.
%
% Writes  <plots_dir>/cycle_profile/CYCLE_PROFILE_{AGE,SURFACE}__<pair>.png
%         <tables_dir>/cycle_profile/CYCLE_PROFILE_SPM_CLUSTERS.csv, CYCLE_PROFILE_DOMAINS.csv

    CP = HC.cycle_profile;
    if ~CP.enable, return; end
    if C.analysis.coherence_metric ~= "coactive"
        fprintf('\nh_cycle_profile_spm: skipped (needs C.analysis.coherence_metric = "coactive").\n');
        return;
    end
    fprintf('\nCoherence along the gait cycle (co-active window), SPM / SnPM...\n');
    if exist(C.paths.toolboxes.spm1d, 'dir'), addpath(genpath(C.paths.toolboxes.spm1d)); end
    plotDir = fullfile(HC.io.plots_dir, 'cycle_profile');
    tabDir = fullfile(HC.io.tables_dir, 'cycle_profile');
    if ~exist(plotDir, 'dir'), mkdir(plotDir); end
    if ~exist(tabDir, 'dir'), mkdir(tabDir); end

    W = C.g_coherence.params;
    nT = W.n_interp_time; tp = linspace(0, 100, nT);
    th = W.poi_gating.threshold;
    bands = reshape(string(C.shared_wavelet.band_names), 1, []);
    pairs = reshape(string(HC.analysis.pairs_to_analyze), 1, []);
    ageOrder = reshape(string(C.plotting.age_order), 1, []);
    condOrder = reshape(string(C.plotting.condition_order), 1, []);

    S = unique(table(string(T_subj.subject), string(T_subj.age_group), T_subj.AgeYears, ...
        'VariableNames', {'subject', 'age_group', 'AgeYears'}), 'rows');
    T_row = readtable(fullfile(HC.io.tables_dir, 'T_row_before_leg_average.csv'), 'TextType', 'string');
    T_row.key = T_row.subject + "|" + T_row.condition + "|" + T_row.leg + "|" + T_row.pair_name;

    %% 1. Per-signal profiles
    PR = struct();
    for b = bands
        L = load(HC.io.coh_mat_band.(b), 'COHERENCE_RESULTS');
        CR = L.COHERENCE_RESULTS;
        rows = {}; A = []; P1 = []; P2 = [];
        for s = string(fieldnames(CR))'
            for c = string(fieldnames(CR.(s)))'
                for l = string(fieldnames(CR.(s).(c)))'
                    for p = string(fieldnames(CR.(s).(c).(l)))'
                        if ~ismember(p, pairs), continue; end
                        R = CR.(s).(c).(l).(p);
                        if ~isfield(R, 'Coherence_equalized') || isempty(R.Coherence_equalized) || ...
                           ~isfield(R.POI, 'gating') || isempty(R.POI.gating.p1_eq), continue; end
                        rg = W.FreqBands.(b);
                        ib = find(freq_in_band(R.Freq, rg));
                        [fb, ord] = sort(R.Freq(ib), 'ascend');
                        a = trapz(fb(:), R.Coherence_equalized(ib(ord), :), 1) / diff(rg);
                        rows(end+1, :) = {s, c, l, p, mean(a(R.POI.indices), 'omitnan')}; %#ok<AGROW>
                        A(end+1, :) = a; P1(end+1, :) = R.POI.gating.p1_eq; P2(end+1, :) = R.POI.gating.p2_eq; %#ok<AGROW>
                    end
                end
            end
        end
        T = cell2table(rows, 'VariableNames', {'subject', 'condition', 'leg', 'pair_name', 'auc_from_profile'});
        [ok, i] = ismember(T.subject + "|" + T.condition + "|" + T.leg + "|" + T.pair_name, T_row.key);
        ref = nan(height(T), 1); ref(ok) = T_row.(b + "_AUC_norm")(i(ok));
        fprintf('  %s: %d signals; max |AUC from the profile - T_row| = %.2e\n', b, sum(ok), max(abs(T.auc_from_profile(ok) - ref(ok))));
        PR.(b) = struct('T', T(ok, :), 'A', A(ok, :), 'P1', P1(ok, :), 'P2', P2(ok, :));
    end

    %% 2. Tests per pair x band
    CL = {}; DOM = {}; FIG = struct();
    for p = pairs
        for b = bands
            Q = PR.(b); sel = Q.T.pair_name == p;
            if ~any(sel), continue; end
            poiMeta = get_pair_poi_metadata(p, C, nT); poi = false(1, nT); poi(poiMeta.indices) = true;
            coact = mean(Q.P1(sel, :) >= th & Q.P2(sel, :) >= th, 1);
            win = poi & coact >= CP.common_threshold;
            segs = local_segments(win, CP.min_segment_points);
            roi = false(1, nT); for k = 1:numel(segs), roi(segs{k}) = true; end

            % legs averaged within subject x surface
            Ts = Q.T(sel, :); As = Q.A(sel, :);
            [g, gk] = findgroups(Ts.subject + "|" + Ts.condition);
            Y = zeros(max(g), nT);
            for k = 1:max(g), Y(k, :) = mean(As(g == k, :), 1, 'omitnan'); end
            parts = split(gk, "|"); subj = parts(:, 1); cond = parts(:, 2);
            [okS, iS] = ismember(subj, S.subject);
            Y = Y(okS, :); subj = subj(okS); cond = cond(okS);
            grp = S.age_group(iS(okS)); ageY = S.AgeYears(iS(okS));

            % participants' mean curves (age)
            [us, ~, j] = unique(subj);
            Ym = zeros(numel(us), nT);
            for k = 1:numel(us), Ym(k, :) = mean(Y(j == k, :), 1, 'omitnan'); end
            [~, iu] = ismember(us, S.subject); xAge = S.AgeYears(iu); gAge = S.age_group(iu);

            % complete cases (age group x surface)
            nc = arrayfun(@(q) numel(unique(cond(subj == q))), subj);
            cc = nc == numel(condOrder);
            [~, Ai] = ismember(grp(cc), ageOrder); [~, Bi] = ismember(cond(cc), condOrder);
            [~, ~, Si] = unique(subj(cc));
            Ycc = Y(cc, :); nCC = numel(unique(subj(cc)));

            eff = ["age group", "surface", "age group x surface"];
            % parametric SPM, ROI
            spm = spm1d.stats.anova2onerm(Ycc, Ai, Bi, Si, 'roi', roi); spmi = spm.inference(CP.alpha);
            for e = 1:3, CL = local_add(CL, spmi.SPMs{e}, p, b, "SPM, ROI", eff(e), 1:nT, tp, CP.alpha, nCC); end
            spm = spm1d.stats.regress(Ym, xAge, 'roi', roi); spmi = spm.inference(CP.alpha, 'two_tailed', true);
            CL = local_add(CL, spmi, p, b, "SPM, ROI", "age (years)", 1:nT, tp, CP.alpha, numel(us));
            % SnPM per segment, Bonferroni
            aSeg = CP.alpha / max(1, numel(segs));
            for k = 1:numel(segs)
                rng(CP.nonparam_seed, 'twister');
                snpm = spm1d.stats.nonparam.anova2onerm(Ycc(:, segs{k}), Ai, Bi, Si); snpmi = snpm.inference(aSeg, 'iterations', CP.nonparam_iterations);
                for e = 1:3, CL = local_add(CL, snpmi.SPMs{e}, p, b, "SnPM, segment " + k, eff(e), segs{k}, tp, aSeg, nCC); end
                rng(CP.nonparam_seed, 'twister');
                snpm = spm1d.stats.nonparam.regress(Ym(:, segs{k}), xAge); snpmi = snpm.inference(aSeg, 'two_tailed', true, 'iterations', CP.nonparam_iterations);
                CL = local_add(CL, snpmi, p, b, "SnPM, segment " + k, "age (years)", segs{k}, tp, aSeg, numel(us));
            end

            % slope per 10 years and 95 % CI along the cycle
            n = numel(xAge); xc = xAge - mean(xAge);
            bb = (xc' * (Ym - mean(Ym, 1))) / (xc' * xc);
            res = Ym - mean(Ym, 1) - xc * bb;
            se = sqrt(sum(res.^2, 1) / (n - 2) / (xc' * xc));
            tq = tinv(0.975, n - 2);

            DOM(end+1, :) = {p, b, strjoin(cellfun(@(q) sprintf('%.0f-%.0f%%', tp(q(1)), tp(q(end))), segs, 'UniformOutput', false), ', '), ...
                sum(roi), numel(us), nCC}; %#ok<AGROW>
            FIG.(p).(b) = struct('Ym', Ym, 'gAge', gAge, 'Y', Y, 'cond', cond, 'roi', roi, 'poi', poi, 'coact', coact, ...
                'slope10', 10 * bb, 'ci10', 10 * [bb - tq * se; bb + tq * se]);
        end
    end
    TCL = cell2table(CL, 'VariableNames', {'pair_name', 'band', 'method', 'effect', 'n_subjects', 'alpha_used', 'h0_rejected', ...
        'cluster_start_pct', 'cluster_end_pct', 'cluster_extent_pct', 'cluster_p', 'direction'});
    writetable(TCL, fullfile(tabDir, 'CYCLE_PROFILE_SPM_CLUSTERS.csv'));
    TD = cell2table(DOM, 'VariableNames', {'pair_name', 'band', 'domain', 'n_points', 'n_subjects_age', 'n_subjects_complete_surfaces'});
    writetable(TD, fullfile(tabDir, 'CYCLE_PROFILE_DOMAINS.csv'));
    disp(TD);
    disp(TCL(TCL.h0_rejected, :));

    %% 3. Figures
    for p = pairs
        if ~isfield(FIG, p), continue; end
        for what = ["age", "surface"]
            f = figure('Visible', HC.plot.visible, 'Color', 'w', 'Position', [60 60 1300 780]);
            tl = tiledlayout(f, 3, numel(bands), 'TileSpacing', 'compact', 'Padding', 'compact');
            for ib = 1:numel(bands)
                b = bands(ib);
                if ~isfield(FIG.(p), b), continue; end
                Fq = FIG.(p).(b);
                ax = nexttile(tl, ib, [2 1]); hold(ax, 'on');
                if what == "age"
                    levels = ageOrder; gv = Fq.gAge; Yp = Fq.Ym; colf = @(x) get_age_color(x, C); field = 'age_group';
                    barRows = {"age (years)", "Age (years)"; "age group", "Age groups"};
                else
                    levels = condOrder; gv = Fq.cond; Yp = Fq.Y; colf = @(x) get_condition_color(x, C); field = 'condition';
                    barRows = {"surface", "Surface"; "age group x surface", "Age group × surface"};
                end
                % group means first, so the background can be drawn underneath
                M = {}; SE = {}; lab = {}; cols = {};
                for k = 1:numel(levels)
                    yk = Yp(gv == levels(k), :);
                    if isempty(yk), continue; end
                    M{end+1} = mean(yk, 1, 'omitnan'); SE{end+1} = std(yk, 0, 1, 'omitnan') ./ sqrt(size(yk, 1)); %#ok<AGROW>
                    lab{end+1} = sprintf('%s (n=%d)', get_pretty_group_label(levels(k), field, C), size(yk, 1)); %#ok<AGROW>
                    cols{end+1} = colf(levels(k)); %#ok<AGROW>
                end
                yAll = [cell2mat(M') + cell2mat(SE'); cell2mat(M') - cell2mat(SE')];
                yl = [min(yAll(:)) max(yAll(:))]; yl = yl + [-0.05 0.32] * diff(yl);
                local_shade(ax, tp, Fq.roi, yl, [0.91 0.91 0.91]);
                local_shade(ax, tp, Fq.poi & ~Fq.roi, yl, [0.97 0.97 0.96]);
                hh = gobjects(1, numel(M));
                for k = 1:numel(M)
                    fill(ax, [tp fliplr(tp)], [M{k} + SE{k}, fliplr(M{k} - SE{k})], cols{k}, 'FaceAlpha', 0.15, 'EdgeColor', 'none', 'HandleVisibility', 'off');
                    hh(k) = plot(ax, tp, M{k}, '-', 'Color', cols{k}, 'LineWidth', 1.8);
                end
                yline(ax, 0.1, ':', '1/N', 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off', 'LabelHorizontalAlignment', 'left');
                % significant clusters (SnPM, per segment), as bars with stars
                for r = 1:size(barRows, 1)
                    yb = yl(2) - (0.06 + 0.08 * (r - 1)) * diff(yl);
                    selc = TCL.h0_rejected & TCL.pair_name == p & TCL.band == b & TCL.effect == barRows{r, 1} & startsWith(TCL.method, "SnPM");
                    for q = find(selc)'
                        local_bar(ax, TCL.cluster_start_pct(q), TCL.cluster_end_pct(q), yb, TCL.cluster_p(q));
                    end
                    text(ax, 21, yb, barRows{r, 2}, 'FontSize', 8, 'Color', [0.25 0.25 0.25], 'VerticalAlignment', 'middle');
                end
                ylim(ax, yl); xlim(ax, [0 100]); grid(ax, 'on'); set(ax, 'XTickLabel', [], 'Layer', 'top');
                ylabel(ax, 'Coherence (band-integrated, AUC_{norm})');
                title(ax, sprintf('%s', b), 'FontWeight', 'bold');
                % co-activation (dotted, right axis), kept below the cluster bars
                yyaxis(ax, 'right');
                plot(ax, tp, Fq.coact, ':', 'Color', [0.35 0.35 0.35], 'LineWidth', 1.3, 'HandleVisibility', 'off');
                ylim(ax, [0 1.45]); set(ax, 'YTick', 0:0.25:1); ylabel(ax, 'Share of legs co-active (dotted)'); ax.YAxis(2).Color = [0.35 0.35 0.35];
                yyaxis(ax, 'left'); ax.YAxis(1).Color = [0.15 0.15 0.15];
                if ib == 1
                    lgd = legend(ax, hh, lab, 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 9, 'Interpreter', 'none');
                    lgd.Layout.Tile = 'south';
                end

                % lower panel: data first, then background, then lines
                ax2 = nexttile(tl, 2 * numel(bands) + ib); hold(ax2, 'on');
                if what == "age"
                    yl2 = [min(Fq.ci10(:)) max(Fq.ci10(:))];
                else
                    m3 = arrayfun(@(k) mean(Fq.Y(Fq.cond == condOrder(k), :), 1, 'omitnan'), 1:numel(condOrder), 'UniformOutput', false);
                    mFlat = m3{condOrder == "Flat"};
                    dd = cell2mat(cellfun(@(m) m - mFlat, m3(condOrder ~= "Flat"), 'UniformOutput', false)');
                    yl2 = [min(dd(:)) max(dd(:))];
                end
                yl2 = yl2 + [-0.08 0.08] * diff(yl2);
                local_shade(ax2, tp, Fq.roi, yl2, [0.91 0.91 0.91]);
                local_shade(ax2, tp, Fq.poi & ~Fq.roi, yl2, [0.97 0.97 0.96]);
                if what == "age"
                    fill(ax2, [tp fliplr(tp)], [Fq.ci10(1, :) fliplr(Fq.ci10(2, :))], [0.5 0.5 0.5], 'FaceAlpha', 0.25, 'EdgeColor', 'none');
                    plot(ax2, tp, Fq.slope10, 'k-', 'LineWidth', 1.3);
                    ylabel(ax2, 'Age slope per 10 years (95% CI)');
                else
                    ks = find(condOrder ~= "Flat");
                    for k = 1:numel(ks)
                        plot(ax2, tp, dd(k, :), '-', 'Color', get_condition_color(condOrder(ks(k)), C), 'LineWidth', 1.3);
                    end
                    ylabel(ax2, 'Difference from Flat');
                end
                yline(ax2, 0, ':', 'Color', [0.3 0.3 0.3]);
                ylim(ax2, yl2); xlim(ax2, [0 100]); grid(ax2, 'on'); set(ax2, 'Layer', 'top');
                xlabel(ax2, '% gait cycle (0 = heel strike)');
            end
            sgtitle(sprintf('%s | coherence along the gait cycle (grey: common window, POI instants where ≥ 50 %% of legs are co-active, tested here only; light grey: rest of the POI; dotted: share of legs co-active; bars: SnPM clusters)', ...
                strrep(p, '_', '–')), 'FontSize', 11);
            exportgraphics(f, fullfile(plotDir, sprintf('CYCLE_PROFILE_%s__%s.png', upper(what), p)), 'Resolution', 150);
            close(f);
        end
    end
end

%% Local functions
function CL = local_add(CL, si, p, b, method, effect, idx, tp, a, n)
    rej = logical(si.h0reject); cl = si.clusters;
    if ~rej || isempty(cl)
        CL(end+1, :) = {p, b, method, effect, n, a, false, NaN, NaN, NaN, NaN, ""};
        return;
    end
    for i = 1:numel(cl)
        ep = cl{i}.endpoints;
        % spm1d endpoints are 0-based node coordinates: node e is idx(e + 1)
        i1 = max(1, min(numel(idx), ceil(ep(1)) + 1)); i2 = max(i1, min(numel(idx), floor(ep(2)) + 1));
        z = si.z(i1:i2); z = z(isfinite(z)); dir = "";
        if ~isempty(z) && isequal(si.STAT, 'T'), dir = string(sign(mean(z))).replace(["1", "-1"], ["+", "-"]); end
        CL(end+1, :) = {p, b, method, effect, n, a, true, tp(idx(i1)), tp(idx(i2)), 100 * (i2 - i1 + 1) / numel(tp), get_cluster_p(cl, i), dir}; %#ok<AGROW>
    end
end

function segs = local_segments(m, minLen)
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1;
    runs = arrayfun(@(k) st(k):en(k), 1:numel(st), 'UniformOutput', false);
    if numel(runs) >= 2 && runs{1}(1) == 1 && runs{end}(end) == numel(m)
        runs{1} = [runs{end}, runs{1}]; runs(end) = [];
    end
    segs = runs(cellfun(@numel, runs) >= minLen);
end

function local_shade(ax, tp, m, yl, col)
    d = diff([false, m, false]); st = find(d == 1); en = find(d == -1) - 1;
    for k = 1:numel(st)
        patch(ax, tp([st(k) en(k) en(k) st(k)]), yl([1 1 2 2]), col, 'EdgeColor', 'none', 'FaceAlpha', 1, 'HandleVisibility', 'off');
    end
end

function local_bar(ax, x1, x2, y, pval)
    stars = repmat('*', 1, sum(pval < [0.05 0.01 0.001]));
    if isempty(stars), stars = 'n.s.'; end
    segsX = {[x1 x2]};
    if x2 < x1, segsX = {[x1 100], [0 x2]}; end
    for k = 1:numel(segsX)
        plot(ax, segsX{k}, [y y], 'k-', 'LineWidth', 2, 'HandleVisibility', 'off');
    end
    xm = mean(segsX{1});
    text(ax, xm, y, stars, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontWeight', 'bold', 'FontSize', 10);
end
