% VC3C_ACC_BANDWIDTH  Validity check 3c (read-only): bandwidth of the Delsys
% accelerometer channels in the C3D files. The ACC stream is thought to be
% sampled at ~74 Hz and resampled to 2000 Hz by Vicon; then it carries no
% content above ~37 Hz. Welch spectrum of every ACC axis of the TAprox and
% TAdist sensors in one trial per participant x surface.
% Writes  Results/validity_checks/vc3_activity/ACC_BANDWIDTH.csv/.png

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc3_activity');
Fc = dir(fullfile(C.paths.data_dir, '**', '*.c3d'));
Fc = Fc(~cellfun(@isempty, regexp({Fc.name}, '^CTL_\d+_(Plat|Medium|High)_01\.c3d$')));
rows = {}; PS = [];
for k = 1:numel(Fc)
    acq = btkReadAcquisition(fullfile(Fc(k).folder, Fc(k).name)); an = btkGetAnalogs(acq); fs = btkGetAnalogFrequency(acq); btkCloseAcquisition(acq);
    nm = string(fieldnames(an)); acc = nm(~cellfun(@isempty, regexp(nm, '^Sensor_\d+_ACC[XYZ]\d+$')));
    for a = acc'
        y = double(an.(a)); if numel(y) < 4 * fs || std(y) == 0, continue; end
        [p, f] = pwelch(y - mean(y), hann(2 * fs), fs, 4 * fs, fs);
        band = @(lo, hi) mean(p(f >= lo & f <= hi));
        rows(end+1, :) = {string(Fc(k).name), a, fs, 10 * log10(band(38, 60) / band(10, 30)), 10 * log10(band(80, 200) / band(10, 30))}; %#ok<SAGROW>
        PS(:, end+1) = p(f <= 120); %#ok<SAGROW>
    end
end
T = cell2table(rows, 'VariableNames', {'file','channel','fs','dB_38_60_vs_10_30','dB_80_200_vs_10_30'});
writetable(T, fullfile(outDir, 'ACC_BANDWIDTH.csv'));
fprintf('%d ACC channels from %d files: 38-60 Hz vs 10-30 Hz median %.1f dB (IQR %.1f to %.1f); 80-200 Hz %.1f dB\n', height(T), numel(Fc), ...
    median(T.dB_38_60_vs_10_30), prctile(T.dB_38_60_vs_10_30, 25), prctile(T.dB_38_60_vs_10_30, 75), median(T.dB_80_200_vs_10_30));
fg = f(f <= 120); md = median(10 * log10(PS), 2);
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 800 400]);
ax = axes(fig); plot(ax, fg, md, 'k', 'LineWidth', 1.5); hold(ax, 'on'); grid(ax, 'on');
xline(ax, 37.1, '--', '37 Hz (74 Hz / 2)'); xlabel(ax, 'Hz'); ylabel(ax, 'power (dB)');
title(ax, sprintf('Median Welch spectrum of %d accelerometer channels (C3D, 2000 Hz)', height(T)), 'FontWeight', 'normal');
exportgraphics(fig, fullfile(outDir, 'ACC_BANDWIDTH.png'), 'Resolution', 130); close(fig);
