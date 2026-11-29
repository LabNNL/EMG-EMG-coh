% S4B_CYCLE_PROFILE_FIGURE  Figure of step 4.3, drawn from Results/acquisition_audit/delsys_bandwidth_check/S4_CYCLE_PROFILES.mat
% (written by s4_artifact.m, which also calls this script).
%
% Top: median EMG-EMG coherence over the gait cycle per band. Bottom: the
% probability that both muscles of the pair are inside a detected burst.
% Dashed lines: contralateral heel strike and toe-off (medians); the cycle
% starts and ends at the ipsilateral heel strike. Shaded: the pair's phase of
% interest in the main analysis.

here = fileparts(mfilename('fullpath'));
outDir = fullfile(fileparts(fileparts(here)), 'Results', 'checks', 'acquisition_audit', 'delsys_bandwidth_check');
L = load(fullfile(outDir, 'S4_CYCLE_PROFILES.mat'));
bands = ["Alpha_8_12", "Beta_13_20", "Beta_20_30", "Gamma_31_60"];
cols = [0.80 0.20 0.20; 0.95 0.55 0.10; 0.25 0.55 0.85; 0.35 0.35 0.35];
poi = struct('TAprox_TAdist', [60 100; 0 20], 'SOL_GM', [0 60]);

fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 14]);
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for ip = 1:2
    pair = ["TAprox_TAdist", "SOL_GM"]; pair = pair(ip);
    mus = "EMG_" + split(pair, "_");
    ax = nexttile(tl, ip); hold(ax, 'on');
    for w = poi.(pair)'
        patch(ax, [w(1) w(2) w(2) w(1)], [0.05 0.05 0.40 0.40], [0.93 0.93 0.93], 'EdgeColor', 'none', 'HandleVisibility', 'off');
    end
    for b = 1:numel(bands)
        if isfield(L.prof.(pair), bands(b))
            plot(ax, L.tp, movmean(median(L.prof.(pair).(bands(b)), 1, 'omitnan'), 15), '-', 'Color', cols(b, :), ...
                'LineWidth', 1.5, 'DisplayName', strrep(extractAfter(bands(b), "_"), "_", "-") + " Hz");
        end
    end
    xline(ax, [L.contraPct L.toPct], '--', {'contra HS', 'toe-off'}, 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off');
    ylim(ax, [0.05 0.35]);
    yline(ax, 0.1, ':', '1/N, N = 10 cycles', 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off', 'FontSize', 7);
    title(ax, strrep(pair, "_", "–") + ": EMG–EMG coherence (median, post-QC)");
    ylabel(ax, 'Coherence'); set(ax, 'FontSize', 8); grid(ax, 'on'); xlim(ax, [0 100]);
    legend(ax, 'Location', 'best', 'FontSize', 7);

    ax = nexttile(tl, ip + 2); hold(ax, 'on');
    area(ax, L.tp, L.burst.(mus(1)) .* L.burst.(mus(2)), 'FaceColor', [0.6 0.6 0.6], 'EdgeColor', 'none', ...
        'FaceAlpha', 0.6, 'DisplayName', 'both bursting');
    plot(ax, L.tp, L.burst.(mus(1)), '-', 'Color', [0.2 0.2 0.2], 'DisplayName', erase(mus(1), "EMG_"));
    plot(ax, L.tp, L.burst.(mus(2)), ':', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.2, 'DisplayName', erase(mus(2), "EMG_"));
    xline(ax, [L.contraPct L.toPct], '--', 'Color', [0.4 0.4 0.4], 'HandleVisibility', 'off');
    ylim(ax, [0 1]); xlim(ax, [0 100]); set(ax, 'FontSize', 8); grid(ax, 'on');
    ylabel(ax, 'P(in a burst)'); xlabel(ax, 'Gait cycle (%, ipsilateral heel strike = 0 and 100)');
    legend(ax, 'Location', 'best', 'FontSize', 7);
end
title(tl, {'Where in the gait cycle the EMG–EMG coherence sits (alpha\_beta\_gamma stage g results, Coherence\_equalized)', ...
    'grey band = phase of interest of the main analysis; curves smoothed over 1.5% of the cycle'}, 'FontSize', 9);
exportgraphics(fig, fullfile(outDir, 'S4_CYCLE_PROFILES.png'), 'Resolution', 200);
close(fig);
