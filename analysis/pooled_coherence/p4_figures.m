function p4_figures(bandSet)
% P4_FIGURES  Figures of the pooled coherence analysis for one band set.
%
% Reads   mat_data/mat_pooled_coherence/bands_<set>/POOLED.mat, TESTS.mat
% Writes  analysis/pooled_coherence/out/bands_<set>/
%           POOLED_SPECTRA.png/.pdf   POI spectra: pair (rows) x surface (columns),
%                                     one line per age group, its 95% CL (dashed)
%                                     and surrogate 95% threshold (dotted)
%           POOLED_MAPS_<pair>.png    pooled time-frequency maps, age group x surface,
%                                     POI marked, contour where coherence > CL
%           DIFFERENCE_TESTS.png      chi2 of the age-group differences, 3.84 line

    C = config_emg(bandSet);
    matDir = fullfile(C.paths.mat_dir, 'mat_pooled_coherence', C.paths.band_set_tag);
    outDir = fullfile(fileparts(mfilename('fullpath')), 'out', C.paths.band_set_tag);
    P = load(fullfile(matDir, 'POOLED.mat')); POOL = P.POOL; Freq = P.Freq; tp = P.tp;
    T = load(fullfile(matDir, 'TESTS.mat'));
    ages = string(C.plotting.age_order); conds = string(C.plotting.condition_order);
    pairs = string(C.h_stats.analysis.pairs_to_analyze);
    fr = [min(Freq) max(Freq)];
    bandShade = {[8 12], 'Alpha'; [13 20], 'Beta'; [20 30], 'HighBeta'; [31 60], 'Gamma'};

    % ---------------- POI spectra ----------------
    fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 15]);
    tl = tiledlayout(fig, numel(pairs), numel(conds), 'TileSpacing', 'compact', 'Padding', 'compact');
    hG = gobjects(numel(ages), 1);
    for p = pairs
        for c = conds
            ax = nexttile(tl); hold(ax, 'on');
            yTop = 0.02;
            for a = 1:numel(ages)
                R = pick(POOL, p, c, ages(a)); if ~isempty(R), yTop = max([yTop; R.coh_poi; R.surr95; R.CL]); end
            end
            yTop = 1.1 * yTop;
            for b = 1:size(bandShade, 1)
                w = bandShade{b, 1};
                if w(2) <= fr(1) || w(1) >= fr(2), continue; end
                col = C.plotting.colors.(bandShade{b, 2});   % the project's band colours
                patch(ax, [max(w(1), fr(1)) w(2) w(2) max(w(1), fr(1))], [0 0 yTop yTop], col, 'FaceAlpha', 0.18, ...
                    'EdgeColor', 'none', 'HandleVisibility', 'off');
            end
            for a = 1:numel(ages)
                R = pick(POOL, p, c, ages(a)); if isempty(R), continue; end
                col = get_age_color(ages(a), C);
                hG(a) = plot(ax, Freq, R.coh_poi, '-', 'Color', col, 'LineWidth', 1.6);
                yline(ax, R.CL, '--', 'Color', col, 'LineWidth', 0.9, 'HandleVisibility', 'off');
                plot(ax, Freq, R.surr95, ':', 'Color', col, 'LineWidth', 1.1, 'HandleVisibility', 'off');
            end
            xlim(ax, fr); ylim(ax, [0 yTop]); grid(ax, 'on'); set(ax, 'FontSize', 8, 'TickDir', 'out');
            title(ax, sprintf('%s | %s', strrep(p, '_', '–'), display_label(c, C)), 'FontSize', 9);
            xlabel(ax, 'Frequency (Hz)'); ylabel(ax, 'Pooled coherence (POI)');
        end
    end
    ok = isgraphics(hG);
    lgd = legend(hG(ok), cellstr(display_label(ages(ok), C)), 'Orientation', 'horizontal', 'Box', 'off', 'FontSize', 8);
    lgd.Layout.Tile = 'south';
    title(tl, {sprintf('Pooled coherence over the phase of interest (%s, %g-%g Hz)', strrep(bandSet, '_', '\_'), fr), ...
        'solid: pooled coherence; dashed: 95% confidence limit 1-0.05^{1/(L-1)}; dotted: surrogate 95% threshold (cycle re-pairing)'}, 'FontSize', 9);
    exportgraphics(fig, fullfile(outDir, 'POOLED_SPECTRA.png'), 'Resolution', 300);
    w = warning('off', 'MATLAB:print:ContentTypeImageSuggested');
    exportgraphics(fig, fullfile(outDir, 'POOLED_SPECTRA.pdf'), 'ContentType', 'vector');
    warning(w); close(fig);

    % ---------------- time-frequency maps ----------------
    for p = pairs
        fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 24 24]);
        tl = tiledlayout(fig, numel(ages), numel(conds), 'TileSpacing', 'compact', 'Padding', 'compact');
        sel = POOL(string({POOL.pair_name}) == p);
        cmax = max(arrayfun(@(R) max(R.coh_map, [], 'all'), sel));
        poiWin = C.physio.phase_windows_pct.(p);
        for a = ages
            for c = conds
                ax = nexttile(tl); hold(ax, 'on');
                R = pick(POOL, p, c, a);
                if isempty(R), axis(ax, 'off'); continue; end
                imagesc(ax, tp, Freq, R.coh_map); axis(ax, 'xy'); clim(ax, [0 cmax]);
                contour(ax, tp, Freq, R.coh_map, [R.CL R.CL], 'w-', 'LineWidth', 0.8);
                xline(ax, [poiWin.start_pct poiWin.end_pct], 'k--', 'LineWidth', 1);
                xlim(ax, [0 100]); ylim(ax, fr); set(ax, 'FontSize', 7, 'Layer', 'top');
                title(ax, sprintf('%s | %s (n = %d)', display_label(a, C), display_label(c, C), R.n_participants), 'FontSize', 8);
            end
        end
        cb = colorbar(ax); cb.Layout.Tile = 'east'; cb.Label.String = 'Pooled coherence';
        xlabel(tl, 'Gait cycle (%)'); ylabel(tl, 'Frequency (Hz)');
        title(tl, {sprintf('%s: pooled coherence over the gait cycle (%s)', strrep(p, '_', '–'), strrep(bandSet, '_', '\_')), ...
            'white contour: above the 95% CL; dashed lines: phase-of-interest limits'}, 'FontSize', 9);
        exportgraphics(fig, fullfile(outDir, "POOLED_MAPS_" + p + ".png"), 'Resolution', 200);
        close(fig);
    end

    % ---------------- difference tests ----------------
    D = T.D;
    fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 15]);
    tl = tiledlayout(fig, numel(pairs), numel(conds), 'TileSpacing', 'compact', 'Padding', 'compact');
    combos = unique(D(:, {'group_1','group_2'}), 'rows', 'stable');
    cols = get(groot, 'defaultAxesColorOrder');
    h = gobjects(height(combos), 1);
    for p = pairs
        for c = conds
            ax = nexttile(tl); hold(ax, 'on');
            for k = 1:height(combos)
                m = D.pair_name == p & D.condition == c & D.group_1 == combos.group_1(k) & D.group_2 == combos.group_2(k);
                if any(m), h(k) = plot(ax, D.freq_Hz(m), D.chi2(m), '-', 'Color', cols(mod(k-1, size(cols, 1)) + 1, :), 'LineWidth', 1.1); end
            end
            yline(ax, 3.84, 'k--', '3.84', 'HandleVisibility', 'off');
            xlim(ax, fr); grid(ax, 'on'); set(ax, 'FontSize', 8);
            title(ax, sprintf('%s | %s', strrep(p, '_', '–'), display_label(c, C)), 'FontSize', 9);
            xlabel(ax, 'Frequency (Hz)'); ylabel(ax, '\chi^2 (1 DOF)');
        end
    end
    lab = display_label(combos.group_1, C) + " vs " + display_label(combos.group_2, C);
    ok = isgraphics(h);
    lgd = legend(h(ok), cellstr(lab(ok)), 'NumColumns', 3, 'Box', 'off', 'FontSize', 7); lgd.Layout.Tile = 'south';
    title(tl, sprintf('Difference of pooled coherence between age groups (Amjad et al. 1997), %s', strrep(bandSet, '_', '\_')), 'FontSize', 9);
    exportgraphics(fig, fullfile(outDir, 'DIFFERENCE_TESTS.png'), 'Resolution', 200);
    close(fig);
end

function R = pick(POOL, p, c, a)
    R = POOL(string({POOL.pair_name}) == p & string({POOL.condition}) == c & string({POOL.age_group}) == a);
end
