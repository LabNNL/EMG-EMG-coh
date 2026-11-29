% S3B_LINEAR_FIGURE  The step-3 spectra on a linear frequency axis (0-60 Hz),
% drawn from Results/acquisition_audit/delsys_bandwidth_check/S3_SPECTRA.mat and S3_FIT_RESULTS.csv (s3_filter_shape).
% Top: power in dB, as in S3_FILTER_SHAPE.png. Bottom: linear power (ratio to
% the 30-60 Hz mean), where 0.5 is the -3 dB point.

here = fileparts(mfilename('fullpath'));
outDir = fullfile(fileparts(fileparts(here)), 'Results', 'checks', 'acquisition_audit', 'delsys_bandwidth_check');
L = load(fullfile(outDir, 'S3_SPECTRA.mat'));
FIT = readtable(fullfile(outDir, 'S3_FIT_RESULTS.csv'), 'TextType', 'string');
hp = @(f, fc, n) 10 * log10((f / fc).^(2*n) ./ (1 + (f / fc).^(2*n)));
f = L.freq;

fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 16]);
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for scale = ["dB", "linear"]
    for kind = ["all", "quiet"]
        ax = nexttile(tl); hold(ax, 'on');
        y = median(L.SP.(kind), 2, 'omitnan');
        b = FIT(FIT.muscle == "all" & FIT.samples == kind, :);   % best generic fit
        curves = {y, 'k-', 1.8, 'median spectrum'; ...
            b.passband_dB + hp(f, b.corner_Hz, b.order), 'r--', 1.3, sprintf('best fit: order %d, %.1f Hz', b.order, b.corner_Hz); ...
            b.passband_dB + hp(f, 10, 2), '-', 1.1, 'Delsys 10-850 mode: 2-pole, 10 Hz'; ...
            b.passband_dB + hp(f, 20, 2), '-', 1.1, 'Delsys 20-450 mode: 2-pole, 20 Hz'};
        cols = {[0 0 0], [0.85 0 0], [0.2 0.5 0.9], [0.9 0.5 0.1]};
        if kind == "all"
            curves(end+1, :) = {median(L.SP.burst, 2, 'omitnan'), ':', 1.2, 'burst samples'};
            cols{end+1} = [0.4 0.4 0.4];
        end
        for c = 1:size(curves, 1)
            v = curves{c, 1};
            if scale == "linear", v = 10 .^ (v / 10); end
            plot(ax, f, v, curves{c, 2}, 'Color', cols{c}, 'LineWidth', curves{c, 3}, 'DisplayName', curves{c, 4});
        end
        xline(ax, [8 12 20], ':', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
        xlim(ax, [0 60]); grid(ax, 'on'); set(ax, 'FontSize', 9);
        xlabel(ax, 'Frequency (Hz)');
        if scale == "dB"
            ylabel(ax, 'Power (dB re mean 30-60 Hz)');
        else
            ylabel(ax, 'Power (ratio to mean 30-60 Hz)');
            yline(ax, 10^(b.passband_dB / 10) / 2, ':', '-3 dB of fitted passband', 'Color', [0.5 0.5 0.5], ...
                'HandleVisibility', 'off', 'FontSize', 7);
        end
        title(ax, sprintf('%s samples, %s', kind, scale));
        loc = 'southeast'; if scale == "linear", loc = 'northeast'; end
        legend(ax, 'Location', loc, 'FontSize', 7);
    end
end
title(tl, {'Raw EMG spectra (TAprox/TAdist/SOL/GM, 1791 channels), linear frequency axis', ...
    'top: dB; bottom: linear power. Dotted lines at 8, 12 and 20 Hz'}, 'FontSize', 9);
exportgraphics(fig, fullfile(outDir, 'S3_FILTER_SHAPE_LINEAR.png'), 'Resolution', 200);
close(fig);
