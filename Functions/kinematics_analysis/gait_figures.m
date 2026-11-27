function gait_figures()
% GAIT_FIGURES  Publication figures of the gait parameters and of the speed
% sensitivity of coherence.
%
% Reads   mat_gait_data/bands_<set>/GAIT_TABLES.mat, GAIT_STATS.mat   (gait_participant_tables, gait_stats)
%         mat_stats_data/bands_<set>/COHERENCE_STATS_...mat           (stage h: T_subj, for the speed-age figure)
% Writes  Results/bands_<set>/png_visualisation/gait_parameters/  (PNG at C.gait.plot.dpi, and vector PDF)
%   Four layouts, each for three parameter sets: the main figure parameters
%   (no suffix), every main parameter (_ALL; for FIG_GAIT_MAIN: FIG_GAIT_SUPP_ALL)
%   and the supplementary parameters (_SUPP_OTHER):
%           FIG_GAIT_MAIN         age group x surface (mean +/- SD)
%           FIG_GAIT_SURFACE      surface only: participants per surface, mean +/- 95% CI,
%                                 brackets = model post hoc contrasts (FDR)
%           FIG_GAIT_AGE          continuous age: participant means over surfaces,
%                                 the model's age line with its 95% CI
%           FIG_GAIT_AGE_GROUPS   the same by age group, mean +/- 95% CI (display only)
%   and   FIG_SPEED_AGE                speed against age, both speed measures
%         FIG_COHERENCE_SPEED_FOREST   age effect on coherence with and without speed
%   Supplementary, on the cycles kept for coherence (gait_stats CONT_B, POSTHOC_B):
%         FIG_GAIT_SURFACE_COH_<PAIR>_<BAND>   FIG_GAIT_SURFACE_ALL on one coherence dataset
%         FIG_GAIT_EFFECT_SIZES_DATASETS       Cohen's d of Medium - Flat and High - Flat,
%                                              all gait cycles vs each coherence dataset
% Settings  C.gait.plot, C.gait.stats
%
% Dots are participants (mean over cycles and legs). p-values come from the
% continuous-age models (FDR within the parameter family). No model is fitted
% here: age lines use the fixed effects that gait_stats saved (CONT_FIT).

    C = config_emg();
    G = C.gait;
    if ~G.plot.enable, return; end
    if ~isfolder(G.io.plot_dir), mkdir(G.io.plot_dir); end
    matDir = fullfile(C.paths.mat_dir, 'mat_gait_data', C.paths.band_set_tag);
    S = load(fullfile(matDir, 'GAIT_TABLES.mat'));
    R = load(fullfile(matDir, 'GAIT_STATS.mat'));
    rng = RandStream('twister', 'Seed', 0);   % same jitter on every run

    T = S.GAIT_ALL;
    sets = {"", G.stats.main_figure_parameters; "_ALL", G.stats.parameters; ...
        "_SUPP_OTHER", G.stats.supplementary_parameters};
    for k = 1:size(sets, 1)
        sfx = sets{k,1}; params = sets{k,2};
        mainName = "FIG_GAIT_MAIN" + sfx;
        if sfx ~= "", mainName = "FIG_GAIT" + replace(sfx, "_ALL", "_SUPP_ALL"); end   % FIG_GAIT_SUPP_ALL, FIG_GAIT_SUPP_OTHER
        out = @(name) fullfile(G.io.plot_dir, name);
        save_figure(age_grid(T, params, R, C), out("FIG_GAIT_AGE" + sfx), G.plot.dpi);
        % the same layouts with the continuous-age model and with the age-group model
        for model = ["continuous", "categorical"]
            tag = "";
            if model == "categorical", tag = "_CATEGORICAL"; end
            save_figure(parameter_grid(T, params, R, model, C, rng), out(mainName + tag), G.plot.dpi);
            save_figure(surface_grid(T, params(params ~= "mfc_m"), R, model, C, rng), ...
                out("FIG_GAIT_SURFACE" + sfx + tag), G.plot.dpi);
            name = "FIG_GAIT_AGE_GROUPS" + sfx;
            if model == "categorical", name = "FIG_GAIT_AGE" + sfx + tag; end
            save_figure(age_group_grid(T, params, R, model, C, rng), out(name), G.plot.dpi);
        end
    end

    fig = speed_age_figure(T, R, C);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_SPEED_AGE'), G.plot.dpi);

    fig = forest_figure(R.SENS, C);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_COHERENCE_SPEED_FOREST'), G.plot.dpi);

    % supplementary: the manipulation check on the cycles kept for coherence
    surfParams = G.stats.parameters(G.stats.parameters ~= "mfc_m");
    U = unique(S.GAIT_COH(:, {'pair_name','band'}), 'rows');
    for k = 1:height(U)
        pb = U(k, :);
        inSet = @(X) X.pair_name == pb.pair_name & X.band == pb.band;
        Tb = S.GAIT_COH(inSet(S.GAIT_COH), :);
        Rb = struct('CONT', R.CONT_B(inSet(R.CONT_B), :), 'CAT', R.CAT_B(inSet(R.CAT_B), :), ...
            'POSTHOC', R.POSTHOC_B(inSet(R.POSTHOC_B), :));
        fig = surface_grid(Tb, surfParams, Rb, "continuous", C, rng);
        tl = findobj(fig, 'Type', 'tiledlayout');
        tl.Title.String = [{sprintf('Cycles kept for coherence: %s, %s (%d participants)', ...
            strrep(pb.pair_name, '_', '–'), pb.band, numel(unique(Tb.subject)))}; tl.Title.String(:)];
        save_figure(fig, fullfile(G.io.plot_dir, "FIG_GAIT_SURFACE_COH_" + upper(pb.pair_name) + "_" + upper(pb.band)), G.plot.dpi);
    end
    save_figure(effect_size_figure(R, surfParams, C), fullfile(G.io.plot_dir, 'FIG_GAIT_EFFECT_SIZES_DATASETS'), G.plot.dpi);
end

% ---------------------------------------------------------------------------

function fig = parameter_grid(T, params, R, model, C, rng)
% Age group x surface: participants, and mean +/- SD per cell.
    P = C.gait.plot;
    ages = string(C.plotting.age_order);
    conds = string(C.plotting.condition_order);
    [fig, tl] = new_grid(numel(params), P);
    off = linspace(-0.25, 0.25, numel(conds));
    hLeg = gobjects(numel(conds), 1);

    for ip = 1:numel(params)
        p = params(ip);
        ax = nexttile(tl); hold(ax, 'on');
        for ia = 1:numel(ages)
            for ic = 1:numel(conds)
                v = T.(p)(T.age_group == ages(ia) & T.condition == conds(ic));
                v = v(isfinite(v));
                if isempty(v), continue; end
                x = ia + off(ic);
                col = get_condition_color(conds(ic), C);
                scatter(ax, x + 0.09 * (rand(rng, size(v)) - 0.5), v, 9, col, P.condition_markers{ic}, ...
                    'filled', 'MarkerFaceAlpha', 0.35, 'MarkerEdgeColor', 'none');
                hLeg(ic) = errorbar(ax, x, mean(v), std(v), P.condition_markers{ic}, 'Color', col, ...
                    'MarkerFaceColor', col, 'MarkerEdgeColor', 'w', 'MarkerSize', 6, 'LineWidth', 1.2, 'CapSize', 3);
            end
        end
        set(ax, 'XTick', 1:numel(ages), 'XTickLabel', cellstr(display_label(ages, C)), 'FontSize', 8, ...
            'TickDir', 'out', 'Box', 'off');
        xlim(ax, [0.5 numel(ages) + 0.5]);
        ylabel(ax, parameter_label(p), 'FontSize', 8);
        grid(ax, 'on'); ax.GridAlpha = 0.08; ax.XGrid = 'off';
        title(ax, p_lines(R, model, p), 'FontSize', 7, 'FontWeight', 'normal', 'Color', [0.25 0.25 0.25]);
    end
    lgd = legend(hLeg(isgraphics(hLeg)), cellstr(display_label(conds(isgraphics(hLeg)), C)), ...
        'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
    lgd.Layout.Tile = 'south';
end

function s = p_lines(R, model, p)
% Surface, age and interaction p (FDR) of the continuous-age or age-group model.
    [tbl, terms] = model_terms(R, model);
    lab = ["Surface", "Age", "Age × surface"];
    s = {};
    for i = 1:3
        q = term_p(tbl, p, terms(i));
        if ~isnan(q)
            s{end+1} = sprintf('%s %s', lab(i), fmt_p(q)); %#ok<AGROW>
        end
    end
end

function [tbl, terms] = model_terms(R, model)
% The results table and the surface / age / interaction term names of a model.
    if model == "categorical"
        tbl = R.CAT; terms = ["condition", "age_group", "age_group:condition"];
    else
        tbl = R.CONT; terms = ["condition", "AgeYears_z", "AgeYears_z:condition"];
    end
end

function fig = surface_grid(T, params, R, model, C, rng)
% Surface only: one dot per participant and surface, mean +/- 95% CI, and
% brackets for the post hoc surface contrasts over all ages that pass FDR.
    P = C.gait.plot;
    conds = string(C.plotting.condition_order);
    [fig, tl] = new_grid(numel(params), P);
    for ip = 1:numel(params)
        p = params(ip);
        ax = nexttile(tl); hold(ax, 'on');
        top = -Inf;
        for ic = 1:numel(conds)
            v = T.(p)(T.condition == conds(ic));
            v = v(isfinite(v));
            col = get_condition_color(conds(ic), C);
            scatter(ax, ic + 0.18 * (rand(rng, size(v)) - 0.5), v, 10, col, P.condition_markers{ic}, ...
                'filled', 'MarkerFaceAlpha', 0.45, 'MarkerEdgeColor', 'none');
            errorbar(ax, ic + 0.3, mean(v), ci95(v), P.condition_markers{ic}, 'Color', col * 0.8, ...
                'MarkerFaceColor', col * 0.8, 'MarkerEdgeColor', 'w', 'MarkerSize', 7, 'LineWidth', 1.4, 'CapSize', 4);
            top = max([top; v]);
        end
        ph = R.POSTHOC(R.POSTHOC.parameter == p & R.POSTHOC.family == "condition_all_ages", :);
        add_brackets(ax, ph, conds, top);
        set(ax, 'XTick', 1:numel(conds), 'XTickLabel', cellstr(display_label(conds, C)), 'FontSize', 8, ...
            'TickDir', 'out', 'Box', 'off');
        xlim(ax, [0.5 numel(conds) + 0.6]);
        ylabel(ax, parameter_label(p), 'FontSize', 8);
        grid(ax, 'on'); ax.GridAlpha = 0.08; ax.XGrid = 'off';
        [tbl, terms] = model_terms(R, model);
        title(ax, sprintf('Surface %s', fmt_p(term_p(tbl, p, terms(1)))), 'FontSize', 7, ...
            'FontWeight', 'normal', 'Color', [0.25 0.25 0.25]);
    end
    title(tl, {sprintf('Effect of the surface (all ages pooled; p from the %s-age model)', model), ...
        'Dots: participants. Markers: mean \pm 95% CI.', 'Brackets: model contrasts, FDR (* <0.05, ** <0.01, *** <0.001)'}, 'FontSize', 8);
end

function fig = age_grid(T, params, R, C)
% Continuous age: participant means over surfaces and the model's age line
% (averaged over surfaces) with its 95% CI.
    P = C.gait.plot;
    ages = string(C.plotting.age_order);
    [fig, tl] = new_grid(numel(params), P);
    h = gobjects(numel(ages), 1);
    for ip = 1:numel(params)
        p = params(ip);
        ax = nexttile(tl); hold(ax, 'on');
        [age, v, grp] = participant_means(T, p);
        xs = linspace(min(age), max(age), 100)';
        [yl, lo, hi] = model_age_line(R, p, xs);
        fill(ax, [xs; flipud(xs)], [lo; flipud(hi)], [0.85 0.85 0.85], 'EdgeColor', 'none', 'FaceAlpha', 0.7);
        for ia = 1:numel(ages)
            k = grp == ages(ia);
            h(ia) = scatter(ax, age(k), v(k), 16, get_age_color(ages(ia), C), P.age_markers{ia}, 'filled', ...
                'MarkerEdgeColor', 'w', 'LineWidth', 0.4);
        end
        plot(ax, xs, yl, '-', 'Color', [0.15 0.15 0.15], 'LineWidth', 1.3);
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridAlpha = 0.08;
        xlabel(ax, 'Age (years)', 'FontSize', 8); ylabel(ax, parameter_label(p), 'FontSize', 8);
        r = R.CONT(R.CONT.parameter == p & R.CONT.term == "AgeYears_z", :);
        title(ax, sprintf('Age %s, %+.3g per 10 years', fmt_p(r.p_fdr), r.slope_per_10y), 'FontSize', 7, ...
            'FontWeight', 'normal', 'Color', [0.25 0.25 0.25]);
    end
    lgd = legend(h, cellstr(display_label(ages, C)), 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
    lgd.Layout.Tile = 'south';
    title(tl, {'Effect of age (surfaces pooled)', ...
        'Dots: participant means over surfaces. Line: model age slope with 95% CI'}, 'FontSize', 8);
end

function fig = age_group_grid(T, params, R, model, C, rng)
% Participant means by age group. With the continuous model the groups are
% for display and p is the continuous age test; with the categorical model p
% is the age-group test, with brackets for the age-group contrasts (FDR).
    P = C.gait.plot;
    ages = string(C.plotting.age_order);
    [fig, tl] = new_grid(numel(params), P);
    [a0, ~, g0] = participant_means(T, params(1));
    % two-line names, ages in whole years, so the labels fit side by side
    tickLab = arrayfun(@(g) sprintf('%s\\newline%.0f–%.0f y', replace(display_label(g, C), " ", "\newline"), ...
        floor(min(a0(g0 == g))), floor(max(a0(g0 == g)))), ages, 'UniformOutput', false);
    for ip = 1:numel(params)
        p = params(ip);
        ax = nexttile(tl); hold(ax, 'on');
        [~, v, grp] = participant_means(T, p);
        top = max(v);
        for ia = 1:numel(ages)
            x = v(grp == ages(ia) & isfinite(v));
            col = get_age_color(ages(ia), C);
            scatter(ax, ia + 0.18 * (rand(rng, size(x)) - 0.5), x, 12, col, P.age_markers{ia}, ...
                'filled', 'MarkerFaceAlpha', 0.6, 'MarkerEdgeColor', 'none');
            errorbar(ax, ia + 0.3, mean(x), ci95(x), P.age_markers{ia}, 'Color', col * 0.75, ...
                'MarkerFaceColor', col * 0.75, 'MarkerEdgeColor', 'w', 'MarkerSize', 7, 'LineWidth', 1.4, 'CapSize', 4);
        end
        set(ax, 'XTick', 1:numel(ages), 'XTickLabel', tickLab, 'TickLabelInterpreter', 'tex', 'FontSize', 6.5, ...
            'XTickLabelRotation', 0, 'TickDir', 'out', 'Box', 'off');
        xlim(ax, [0.5 numel(ages) + 0.6]);
        ylabel(ax, parameter_label(p), 'FontSize', 8);
        grid(ax, 'on'); ax.GridAlpha = 0.08; ax.XGrid = 'off';
        [tbl, terms] = model_terms(R, model);
        if model == "categorical"
            add_brackets(ax, R.POSTHOC(R.POSTHOC.parameter == p & R.POSTHOC.family == "age_all_conditions", :), ages, top);
            ttl = sprintf('Age group %s', fmt_p(term_p(tbl, p, terms(2))));
        else
            ttl = sprintf('Age (continuous) %s', fmt_p(term_p(tbl, p, terms(2))));
        end
        title(ax, ttl, 'FontSize', 7, 'FontWeight', 'normal', 'Color', [0.25 0.25 0.25]);
    end
    if model == "categorical"
        head = {'Effect of age group (surfaces pooled; age-group model)', ...
            'Dots: participant means over surfaces. Markers: group mean \pm 95% CI.', ...
            'Brackets: model contrasts, FDR (* <0.05, ** <0.01, *** <0.001)'};
    else
        head = {'Age groups (display only; the test is continuous age)', ...
            'Dots: participant means over surfaces. Markers: group mean \pm 95% CI'};
    end
    title(tl, head, 'FontSize', 8);
end

function [age, v, grp] = participant_means(T, p)
% One value per participant: mean over surfaces.
    [g, ~] = findgroups(T.subject);
    age = splitapply(@(x) x(1), T.age_years, g);
    grp = splitapply(@(x) x(1), T.age_group, g);
    v = splitapply(@(x) mean(x, 'omitnan'), T.(p), g);
end

function [y, lo, hi] = model_age_line(R, p, years)
% Prediction of the continuous-age model at the given ages, averaged over
% surfaces (effects coding: intercept + age slope), with its 95% CI.
    F = R.CONT_FIT([R.CONT_FIT.parameter] == p);
    z = (years - R.muAge) ./ R.sdAge;
    L = zeros(numel(z), numel(F.beta));
    L(:, F.names == "(Intercept)") = 1;
    L(:, F.names == "AgeYears_z") = z;
    y = L * F.beta;
    se = sqrt(sum((L * F.cov) .* L, 2));
    t = tinv(0.975, F.dfe);
    lo = y - t * se; hi = y + t * se;
end

function add_brackets(ax, ph, levels, top)
% Brackets for the contrasts with p_fdr < 0.05, stacked above the data;
% levels are the x-axis categories in order (at x = 1, 2, ...).
    ph = ph(ph.p_fdr < 0.05, :);
    if isempty(ph), return; end
    x1 = arrayfun(@(c) find(levels == c), ph.level_1); x2 = arrayfun(@(c) find(levels == c), ph.level_2);
    [~, o] = sort(abs(x2 - x1));   % short brackets low, long ones on top
    % the axis grows with every bracket; size the step on the final height so
    % the stars never reach the next bracket
    yl = ylim(ax); step = 0.11 * diff(yl) / max(1 - 0.11 * height(ph), 0.3);
    y = top + 0.4 * step;
    for k = o'
        plot(ax, [x1(k) x1(k) x2(k) x2(k)], [y - 0.2*step, y, y, y - 0.2*step], 'k-', 'LineWidth', 0.8);
        text(ax, mean([x1(k) x2(k)]), y, p_to_stars(ph.p_fdr(k)), 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'FontSize', 8);
        y = y + step;
    end
    ylim(ax, [yl(1), max(yl(2), y + 0.3 * step)]);
end

function p = term_p(CONT, param, term)
    p = CONT.p_fdr(CONT.parameter == param & CONT.term == term);
    if isempty(p), p = NaN; end
end

function e = ci95(v)
    v = v(isfinite(v));
    e = tinv(0.975, max(numel(v) - 1, 1)) * std(v) / sqrt(numel(v));
end

function fig = speed_age_figure(T, R, C)
    P = C.gait.plot;
    ages = string(C.plotting.age_order);
    fig = new_figure(P.width_cm, 7);
    tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    [g, subj] = findgroups(T.subject); %#ok<ASGLU>
    age = splitapply(@(x) x(1), T.age_years, g);
    grp = splitapply(@(x) x(1), T.age_group, g);
    for p = ["speed_dimless", "speed_mps"]
        ax = nexttile(tl); hold(ax, 'on');
        v = splitapply(@(x) mean(x, 'omitnan'), T.(p), g);
        h = gobjects(numel(ages), 1);
        for ia = 1:numel(ages)
            k = grp == ages(ia);
            h(ia) = scatter(ax, age(k), v(k), 22, get_age_color(ages(ia), C), P.age_markers{ia}, 'filled', ...
                'MarkerEdgeColor', 'w', 'LineWidth', 0.5);
        end
        % the continuous-age model (averaged over surfaces) with its 95% CI
        r = R.CONT(R.CONT.parameter == p & R.CONT.term == "AgeYears_z", :);
        xs = linspace(min(age), max(age), 100)';
        [yl, lo, hi] = model_age_line(R, p, xs);
        fill(ax, [xs; flipud(xs)], [lo; flipud(hi)], [0.85 0.85 0.85], 'EdgeColor', 'none', 'FaceAlpha', 0.6);
        plot(ax, xs, yl, '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.2);
        text(ax, 0.98, 0.98, sprintf('Age: %+.3f per 10 years, %s', r.slope_per_10y, fmt_p(r.p_fdr)), ...
            'Units', 'normalized', 'HorizontalAlignment', 'right', 'VerticalAlignment', 'top', 'FontSize', 7);
        xlabel(ax, 'Age (years)', 'FontSize', 8); ylabel(ax, parameter_label(p), 'FontSize', 8);
        set(ax, 'FontSize', 8, 'TickDir', 'out', 'Box', 'off'); grid(ax, 'on'); ax.GridAlpha = 0.08;
    end
    lgd = legend(h, cellstr(display_label(ages, C)), 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
    lgd.Layout.Tile = 'south';
    title(tl, 'Walking speed (participant mean over surfaces)', 'FontSize', 9);
end

function fig = forest_figure(SENS, C)
% Age slope of each coherence model: original, same rows, adjusted for speed.
    P = C.gait.plot;
    A = SENS(SENS.term == "AgeYears_z", :);
    models = unique(A(:, {'pair_name','metric'}), 'stable');
    versions = {"speed_dimless", "original"; "speed_dimless", "original_same_rows"; ...
        "speed_dimless", "speed_adjusted"; "speed_mps", "speed_adjusted"};
    vLab = {'Primary model', 'Same rows', '+ dimensionless speed', '+ speed (m/s)'};
    vCol = [0.35 0.35 0.35; 0.65 0.65 0.65; 0.05 0.05 0.05; 0.45 0.45 0.45];   % versions, not conditions: neutral
    vMk = {'o', 'o', 's', '^'};
    fig = new_figure(P.width_cm * 0.6, 2.2 + 1.5 * height(models));
    ax = axes(fig); hold(ax, 'on');
    yt = []; ytl = {};
    h = gobjects(size(versions, 1), 1);
    for m = 1:height(models)
        y0 = (height(models) - m + 1) * (size(versions, 1) + 1.5);
        for v = 1:size(versions, 1)
            r = A(A.pair_name == models.pair_name(m) & A.metric == models.metric(m) & ...
                A.speed_measure == versions{v,1} & A.version == versions{v,2}, :);
            y = y0 - v;
            plot(ax, [r.ci_low r.ci_high], [y y], '-', 'Color', vCol(v, :), 'LineWidth', 1.2);
            h(v) = plot(ax, r.estimate, y, vMk{v}, 'Color', vCol(v, :), 'MarkerFaceColor', vCol(v, :), 'MarkerSize', 5);
            text(ax, max(A.ci_high) * 1.05, y, fmt_p(r.p_holm, 'p_{Holm}'), 'FontSize', 7, 'VerticalAlignment', 'middle');
        end
        yt(end+1) = y0 - (size(versions, 1) + 1) / 2; %#ok<AGROW>
        ytl{end+1} = sprintf('%s | %s', strrep(models.pair_name(m), '_', '–'), extractBefore(models.metric(m), '_')); %#ok<AGROW>
    end
    xline(ax, 0, ':', 'Color', [0.4 0.4 0.4]);
    [yt, o] = sort(yt);
    set(ax, 'YTick', yt, 'YTickLabel', ytl(o), 'FontSize', 8, 'TickDir', 'out', 'Box', 'off');
    xlim(ax, [min(A.ci_low) * 1.1 - 0.002, max(A.ci_high) * 1.35]);
    xlabel(ax, 'Age effect on coherence (AUC_{norm} per SD of age, 95% CI)', 'FontSize', 8);
    legend(ax, h, vLab, 'Location', 'southoutside', 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 7, 'NumColumns', 2);
end

function fig = effect_size_figure(R, params, C)
% Cohen's d of Medium - Flat and High - Flat over all ages (age-group model
% contrasts, d = difference / sqrt(subject + residual variance)), on all gait
% cycles and on the cycles kept for each coherence dataset. Positive = higher
% on the uneven surface.
    P = C.gait.plot;
    sets = {"All gait cycles", R.POSTHOC};
    U = unique(R.POSTHOC_B(:, {'pair_name','band'}), 'rows');
    for k = 1:height(U)
        sets(end+1, :) = {sprintf('Kept: %s %s', strrep(U.pair_name(k), '_', '–'), U.band(k)), ...
            R.POSTHOC_B(R.POSTHOC_B.pair_name == U.pair_name(k) & R.POSTHOC_B.band == U.band(k), :)}; %#ok<AGROW>
    end
    nS = size(sets, 1);
    sCol = [0.05 0.05 0.05; repmat(0.55, nS - 1, 3)];   % datasets, not conditions: neutral
    sMk = {'o', 's', '^', 'd', 'v', '>'};
    contrasts = ["Medium", "High"];
    fig = new_figure(P.width_cm, 3 + 0.75 * numel(params));
    tl = tiledlayout(fig, 1, numel(contrasts), 'TileSpacing', 'compact', 'Padding', 'compact');
    h = gobjects(nS, 1);
    for ic = 1:numel(contrasts)
        ax = nexttile(tl); hold(ax, 'on');
        for ip = 1:numel(params)
            y0 = numel(params) - ip + 1;
            for j = 1:nS
                ph = sets{j, 2};
                r = ph(ph.parameter == params(ip) & ph.family == "condition_all_ages" & ...
                    ph.level_1 == "Flat" & ph.level_2 == contrasts(ic), :);
                if isempty(r), continue; end
                scale = r.cohens_d / r.difference;   % 1 / sd_total
                y = y0 + (j - (nS + 1) / 2) * 0.13;
                if isfinite(scale)
                    plot(ax, -[r.ci_high r.ci_low] * scale, [y y], '-', 'Color', sCol(j, :), 'LineWidth', 1);
                end
                h(j) = plot(ax, -r.cohens_d, y, sMk{j}, 'Color', sCol(j, :), 'MarkerFaceColor', sCol(j, :), ...
                    'MarkerEdgeColor', 'w', 'MarkerSize', 5);
            end
        end
        xline(ax, 0, ':', 'Color', [0.4 0.4 0.4]);
        set(ax, 'YTick', 1:numel(params), 'YTickLabel', cellstr(arrayfun(@parameter_label, flip(params), 'UniformOutput', false)), ...
            'FontSize', 8, 'TickDir', 'out', 'Box', 'off');
        if ic > 1, ax.YTickLabel = {}; end
        ylim(ax, [0.4 numel(params) + 0.6]);
        grid(ax, 'on'); ax.GridAlpha = 0.08; ax.YGrid = 'off';
        xlabel(ax, sprintf('Cohen''s d, %s − Flat (95%% CI)', contrasts(ic)), 'FontSize', 8);
        title(ax, sprintf('%s vs Flat', contrasts(ic)), 'FontSize', 8, 'FontWeight', 'normal');
    end
    linkaxes(findobj(fig, 'Type', 'axes'), 'x');
    lgd = legend(h(isgraphics(h)), cellstr(string(sets(isgraphics(h), 1))), 'Orientation', 'horizontal', ...
        'Box', 'off', 'FontSize', 7, 'NumColumns', 3);
    lgd.Layout.Tile = 'south';
    title(tl, {'Effect of the surface on gait: all gait cycles vs the cycles kept for each coherence dataset', ...
        'Contrasts of the age-group model over all ages; positive = higher on the uneven surface'}, 'FontSize', 8);
end

% ---------------------------------------------------------------------------

function s = parameter_label(p)
    L = struct('speed_dimless', 'Dimensionless speed v/\surd(gL_0)', 'speed_mps', 'Speed (m/s)', ...
        'cadence_spm', 'Cadence (steps/min)', 'stride_length_norm', 'Stride length / L_0', ...
        'step_width_m', 'Step width (m)', 'stance_pct', 'Stance (% cycle)', ...
        'double_support_pct', 'Double support (% cycle)', 'cv_stride_time_pct', 'Stride time CV (%)', ...
        'cv_stride_length_pct', 'Stride length CV (%)', 'cv_step_width_pct', 'Step width CV (%)', ...
        'mfc_m', 'Min. foot clearance (m), Flat', 'stride_time_s', 'Stride time (s)', ...
        'stride_length_m', 'Stride length (m)', 'step_length_m', 'Step length (m)', ...
        'step_asymmetry_pct', 'Step length asymmetry (%)', 'speed_heel_mps', 'Speed from heel (m/s)');
    if isfield(L, p), s = L.(p); else, s = strrep(p, '_', ' '); end
end

function s = fmt_p(p, name)
    if nargin < 2, name = 'p'; end
    if p < 0.001
        s = sprintf('%s < 0.001', name);
    else
        s = sprintf('%s = %.3f', name, p);
    end
end

function [fig, tl] = new_grid(n, P)
% 1-3 panels in a row, 4 in 2 x 2, 5-6 in 2 x 3, more in rows of 4.
    if n <= 3, nr = 1; nc = n; elseif n == 4, nr = 2; nc = 2; elseif n <= 6, nr = 2; nc = 3; else, nc = 4; nr = ceil(n / 4); end
    w = P.width_cm;                      % two-column width for 3-4 columns
    if nc < 3, w = P.width_cm * nc / 3 + 1; end
    fig = new_figure(w, 5.4 * nr + 1.2);
    tl = tiledlayout(fig, nr, nc, 'TileSpacing', 'compact', 'Padding', 'compact');
end

function fig = new_figure(wCm, hCm)
    fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 wCm hCm]);
end

function save_figure(fig, base, dpi)
    exportgraphics(fig, base + ".png", 'Resolution', dpi);
    w = warning('off', 'MATLAB:print:ContentTypeImageSuggested');   % vector PDF on purpose
    exportgraphics(fig, base + ".pdf", 'ContentType', 'vector');
    warning(w);
    close(fig);
end
