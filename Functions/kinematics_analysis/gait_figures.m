function gait_figures()
% GAIT_FIGURES  Publication figures of the gait parameters and of the speed
% sensitivity of coherence.
%
% Reads   mat_gait_data/bands_<set>/GAIT_TABLES.mat, GAIT_STATS.mat   (gait_participant_tables, gait_stats)
%         mat_stats_data/bands_<set>/COHERENCE_STATS_...mat           (stage h: T_subj, for the speed-age figure)
% Writes  Results/bands_<set>/png_visualisation/gait_parameters/  (PNG at C.gait.plot.dpi, and vector PDF)
%           FIG_GAIT_MAIN                main gait parameters by age group x condition
%           FIG_GAIT_SUPP_ALL            every analysed parameter (foot clearance: Flat only)
%           FIG_SPEED_AGE                participant speed against continuous age
%           FIG_COHERENCE_SPEED_FOREST   age effect on coherence with and without speed
% Settings  C.gait.plot, C.gait.stats
%
% Dots are participants (mean over cycles and legs); markers are the mean
% +/- SD of each age group x condition. Panel-title p-values come from the
% continuous-age models (FDR across parameters); no model is fitted here
% except the age line of FIG_SPEED_AGE, refitted with fit_h_lme.

    C = config_emg();
    G = C.gait;
    if ~G.plot.enable, return; end
    if ~isfolder(G.io.plot_dir), mkdir(G.io.plot_dir); end
    matDir = fullfile(C.paths.mat_dir, 'mat_gait_data', C.paths.band_set_tag);
    S = load(fullfile(matDir, 'GAIT_TABLES.mat'));
    R = load(fullfile(matDir, 'GAIT_STATS.mat'));
    rng = RandStream('twister', 'Seed', 0);   % same jitter on every run

    fig = parameter_grid(S.GAIT_ALL, G.stats.main_figure_parameters, 2, R.CONT, C, rng);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_GAIT_MAIN'), G.plot.dpi);

    fig = parameter_grid(S.GAIT_ALL, G.stats.parameters, 3, R.CONT, C, rng);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_GAIT_SUPP_ALL'), G.plot.dpi);

    fig = speed_age_figure(S.GAIT_ALL, R.CONT, C);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_SPEED_AGE'), G.plot.dpi);

    fig = forest_figure(R.SENS, C);
    save_figure(fig, fullfile(G.io.plot_dir, 'FIG_COHERENCE_SPEED_FOREST'), G.plot.dpi);
end

% ---------------------------------------------------------------------------

function fig = parameter_grid(T, params, nRows, CONT, C, rng)
    P = C.gait.plot;
    ages = string(C.plotting.age_order);
    conds = string(C.plotting.condition_order);
    nCols = ceil(numel(params) / nRows);
    fig = new_figure(P.width_cm, 5.2 * nRows);
    tl = tiledlayout(fig, nRows, nCols, 'TileSpacing', 'compact', 'Padding', 'compact');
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
        title(ax, p_lines(CONT, p), 'FontSize', 7, 'FontWeight', 'normal', 'Color', [0.25 0.25 0.25]);
    end
    lgd = legend(hLeg(isgraphics(hLeg)), cellstr(display_label(conds(isgraphics(hLeg)), C)), ...
        'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
    lgd.Layout.Tile = 'south';
end

function s = p_lines(CONT, p)
% Condition, age and interaction p (FDR) of the continuous-age model.
    R = CONT(CONT.parameter == p, :);
    lab = containers.Map({'condition', 'AgeYears_z', 'AgeYears_z:condition'}, {'Surface', 'Age', 'Age × surface'});
    s = {};
    for t = ["condition", "AgeYears_z", "AgeYears_z:condition"]
        k = find(R.term == t, 1);
        if ~isempty(k)
            s{end+1} = sprintf('%s %s', lab(char(t)), fmt_p(R.p_fdr(k))); %#ok<AGROW>
        end
    end
end

function fig = speed_age_figure(T, CONT, C)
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
        % age slope of the continuous model, drawn through the participant means
        R = CONT(CONT.parameter == p & CONT.term == "AgeYears_z", :);
        ok = isfinite(v);
        b = R.slope_per_10y / 10;
        xs = linspace(min(age), max(age), 50);
        plot(ax, xs, mean(v(ok)) + b * (xs - mean(age(ok))), '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.2);
        text(ax, 0.98, 0.98, sprintf('Age: %+.3f per 10 years, %s', b * 10, fmt_p(R.p_fdr)), ...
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

% ---------------------------------------------------------------------------

function s = parameter_label(p)
    L = struct('speed_dimless', 'Dimensionless speed v/\surd(gL_0)', 'speed_mps', 'Speed (m/s)', ...
        'cadence_spm', 'Cadence (steps/min)', 'stride_length_norm', 'Stride length / L_0', ...
        'step_width_m', 'Step width (m)', 'stance_pct', 'Stance (% cycle)', ...
        'double_support_pct', 'Double support (% cycle)', 'cv_stride_time_pct', 'Stride time CV (%)', ...
        'cv_stride_length_pct', 'Stride length CV (%)', 'cv_step_width_pct', 'Step width CV (%)', ...
        'mfc_m', 'Min. foot clearance (m), Flat');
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

function fig = new_figure(wCm, hCm)
    fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 wCm hCm]);
end

function save_figure(fig, base, dpi)
    exportgraphics(fig, base + ".png", 'Resolution', dpi);
    exportgraphics(fig, base + ".pdf", 'ContentType', 'vector');
    close(fig);
end
