% S3_FILTER_SHAPE  Step 3 (and 4.2) of the Delsys bandwidth check (read-only).
%
% For every participant x condition x leg x analysed muscle, the raw EMG
% (stage a, before any pipeline filter) is wavelet-transformed (Morlet, wave
% number 7 as in the analysis, 2-60 Hz) over each stretch of continuous
% recording. Power is averaged over three sets of samples:
%   all     every sample inside the cone of influence
%   quiet   samples at least C3.guard_s away from any detected burst of that muscle
%   burst   samples inside a detected burst (stage c, before QC)
% Each channel's spectrum is expressed in dB relative to its mean power over
% 30-60 Hz, then the median across channels is taken (pooled and per muscle).
%
% High-pass models (Butterworth, order 1/2/4, corner 5-25 Hz, flat input) are
% fitted to the 2-40 Hz part of the all-sample and quiet-sample spectra.
%
% Reads   mat_bursts_data/<subject>_EMG_BURSTS.mat (stage c: signal_raw, burst_mask, cycle table)
% Writes  Results/acquisition_audit/delsys_bandwidth_check/S3_SPECTRA.mat, S3_FIT_RESULTS.csv, S3_ATTENUATION.csv,
%         Results/acquisition_audit/delsys_bandwidth_check/S3_BURST_QUIET_RATIO.csv, S3_FILTER_SHAPE.png

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'acquisition_audit', 'delsys_bandwidth_check');
if ~isfolder(outDir), mkdir(outDir); end
muscles = "EMG_" + ["TAprox", "TAdist", "SOL", "GM"] + "_Concat";
guardS = 0.100;
fRange = [2 60];

F = dir(fullfile(C.paths.bursts_dir, '*_EMG_BURSTS.mat'));
rows = {}; SP = struct('all', [], 'quiet', [], 'burst', []); freq = [];
for i = 1:numel(F)
    L = load(fullfile(F(i).folder, F(i).name), 'BURSTS_DET');
    subj = string(setdiff(fieldnames(L.BURSTS_DET), {'meta'}));
    D = L.BURSTS_DET.(subj);
    for cond = string(intersect(fieldnames(D), {'Flat','Medium','High'}))'
        for leg = ["left" "right"]
            if ~isfield(D.(cond), leg), continue; end
            for m = muscles
                if ~isfield(D.(cond).(leg), m), continue; end
                E = D.(cond).(leg).(m);
                [pAll, pQ, pB, n, freq] = channel_power(E, fRange, guardS, C.shared_wavelet.WaveNumber);
                if isempty(pAll), continue; end
                ref = mean(pAll(freq >= 30 & freq <= 60));
                SP.all(:, end+1) = 10 * log10(pAll / ref);
                SP.quiet(:, end+1) = 10 * log10(pQ / ref);
                SP.burst(:, end+1) = 10 * log10(pB / ref);
                b820 = freq >= 8 & freq <= 20; b3060 = freq >= 30 & freq <= 60;
                rows(end+1, :) = {subj, cond, leg, erase(erase(m, "EMG_"), "_Concat"), n(1), n(2), n(3), ...
                    10*log10(mean(pB(b820)) / mean(pQ(b820))), 10*log10(mean(pB(b3060)) / mean(pQ(b3060)))}; %#ok<AGROW>
            end
        end
    end
    fprintf('  %s done (%d channels so far)\n', subj, size(rows, 1));
end
T = cell2table(rows, 'VariableNames', {'subject','condition','leg','muscle','n_all','n_quiet','n_burst', ...
    'burst_vs_quiet_dB_8_20','burst_vs_quiet_dB_30_60'});
save(fullfile(outDir, 'S3_SPECTRA.mat'), 'SP', 'freq', 'T', 'guardS');

% ---- 4.2: burst vs quiet power, per muscle
R = groupsummary(T, 'muscle', 'median', {'burst_vs_quiet_dB_8_20', 'burst_vs_quiet_dB_30_60'});
R = [R; table("all", height(T), median(T.burst_vs_quiet_dB_8_20, 'omitnan'), median(T.burst_vs_quiet_dB_30_60, 'omitnan'), ...
    'VariableNames', R.Properties.VariableNames)];
writetable(R, fullfile(outDir, 'S3_BURST_QUIET_RATIO.csv'));
disp(R);

% ---- 3.2: high-pass fits on the median spectra (pooled and per muscle)
groups = ["all"; unique(T.muscle)];
FIT = table(); ATT = table();
probe = [8 10 13 15 20];
for g = groups'
    sel = true(height(T), 1);
    if g ~= "all", sel = T.muscle == g; end
    for kind = ["all", "quiet"]
        y = median(SP.(kind)(:, sel), 2, 'omitnan');
        [best, fitGrid] = fit_highpass(freq, y, [2 40]);
        FIT = [FIT; [table(g, kind, 'VariableNames', {'muscle','samples'}), struct2table(best)]]; %#ok<AGROW>
        % the two published Delsys modes: 2-pole Butterworth high-pass at
        % 20 Hz (+/- 5 Hz, Trigno guide PM-W01) or at 10 Hz (MAN-039-1-2)
        pub = {"published_20Hz_2pole", 20, 20; "published_20Hz_2pole_tol15_25", 15, 25; "published_10Hz_2pole", 10, 10};
        for q = 1:size(pub, 1)
            b = fitGrid(fitGrid.order == 2 & fitGrid.corner_Hz >= pub{q,2} & fitGrid.corner_Hz <= pub{q,3}, :);
            [~, k] = min(b.rmse_dB);
            FIT = [FIT; [table(g, kind + "_" + pub{q,1}, 'VariableNames', {'muscle','samples'}), b(k, :)]]; %#ok<AGROW>
        end
        if g == "all"
            for n = [1 2 4]
                b = fitGrid(fitGrid.order == n, :);
                [~, k] = min(b.rmse_dB);
                FIT = [FIT; [table(g, kind + "_order" + n, 'VariableNames', {'muscle','samples'}), ...
                    removevars(b(k, :), {})]]; %#ok<AGROW>
            end
            obs = interp1(freq, y, probe) - best.passband_dB;
            pred = hp_db(probe, best.corner_Hz, best.order);
            ref10 = hp_db(probe, 10, 2); ref20 = hp_db(probe, 20, 2);
            ATT = [ATT; table(repmat(kind, numel(probe), 1), probe(:), obs(:), pred(:), ref10(:), ref20(:), ...
                'VariableNames', {'samples','freq_Hz','observed_dB','best_fit_dB','ref_10Hz_2nd_dB','ref_20Hz_2nd_dB'})]; %#ok<AGROW>
        end
    end
end
writetable(FIT, fullfile(outDir, 'S3_FIT_RESULTS.csv'));
writetable(ATT, fullfile(outDir, 'S3_ATTENUATION.csv'));
disp(FIT); disp(ATT);

% ---- 3.3: figure
fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 11]);
tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for kind = ["all", "quiet"]
    ax = nexttile(tl); hold(ax, 'on');
    y = median(SP.(kind), 2, 'omitnan');
    b = FIT(FIT.muscle == "all" & FIT.samples == kind, :);
    plot(ax, freq, y, 'k-', 'LineWidth', 1.8, 'DisplayName', 'median spectrum');
    plot(ax, freq, b.passband_dB + hp_db(freq, b.corner_Hz, b.order), 'r--', 'LineWidth', 1.3, ...
        'DisplayName', sprintf('best fit: order %d, %.1f Hz (RMSE %.2f dB)', b.order, b.corner_Hz, b.rmse_dB));
    plot(ax, freq, b.passband_dB + hp_db(freq, 10, 2), '-', 'Color', [0.2 0.5 0.9], 'LineWidth', 1.1, 'DisplayName', 'Delsys 10-850 mode: 2-pole, 10 Hz');
    plot(ax, freq, b.passband_dB + hp_db(freq, 20, 2), '-', 'Color', [0.9 0.5 0.1], 'LineWidth', 1.1, 'DisplayName', 'Delsys 20-450 mode: 2-pole, 20 Hz');
    if kind == "all"
        plot(ax, freq, median(SP.burst, 2, 'omitnan'), ':', 'Color', [0.4 0.4 0.4], 'LineWidth', 1.2, 'DisplayName', 'burst samples');
    end
    xline(ax, [8 12 20], ':', 'Color', [0.6 0.6 0.6], 'HandleVisibility', 'off');
    set(ax, 'XScale', 'log', 'FontSize', 9); xlim(ax, fRange); grid(ax, 'on');
    xlabel(ax, 'Frequency (Hz)'); ylabel(ax, 'Power (dB re mean 30-60 Hz)');
    title(ax, sprintf('%s samples (%d channels)', kind, size(SP.(kind), 2)));
    legend(ax, 'Location', 'southeast', 'FontSize', 7);
end
title(tl, {'Raw EMG (before pipeline filtering), TAprox/TAdist/SOL/GM, wavelet power (wave number 7)', ...
    sprintf('quiet = at least %.0f ms from any detected burst; fits on 2-40 Hz, flat-input high-pass models', 1000*guardS)}, 'FontSize', 9);
exportgraphics(fig, fullfile(outDir, 'S3_FILTER_SHAPE.png'), 'Resolution', 200);

% ---------------------------------------------------------------------------

function [pAll, pQ, pB, n, freq] = channel_power(E, fRange, guardS, waveNumber)
% Mean wavelet power over all / quiet / burst samples inside the cone of
% influence, accumulated over the stretches of continuous recording.
    fs = E.fs;
    Args = WaveletParameters(fRange(1), fRange(2), 0.5, waveNumber, fs);
    x = E.signal_raw(:); bm = logical(E.burst_mask(:));
    near = movmax(bm, [round(guardS*fs) round(guardS*fs)]);
    runs = continuous_runs(E);
    sA = 0; sQ = 0; sB = 0; nA = 0; nQ = 0; nB = 0; freq = [];
    for r = 1:size(runs, 1)
        idx = runs(r, 1):runs(r, 2);
        if numel(idx) < 2 * fs, continue; end
        [wave, period, ~, coi] = wavelet(x(idx) - mean(x(idx)), Args.DT, Args.Pad, Args.DJ, Args.S0, Args.J1, Args.Mother, Args.Cycles);
        freq = 1 ./ period(:);
        pw = abs(wave).^2;
        inCoi = period(:) <= coi(:)';             % nFreq x nTime
        msk = {inCoi, inCoi & ~near(idx)', inCoi & bm(idx)'};
        sA = sA + sum(pw .* msk{1}, 2); nA = nA + sum(msk{1}, 2);
        sQ = sQ + sum(pw .* msk{2}, 2); nQ = nQ + sum(msk{2}, 2);
        sB = sB + sum(pw .* msk{3}, 2); nB = nB + sum(msk{3}, 2);
    end
    if isempty(freq), pAll = []; pQ = []; pB = []; n = []; return; end
    [freq, o] = sort(freq);
    pAll = sA(o) ./ nA(o); pQ = sQ(o) ./ nQ(o); pB = sB(o) ./ nB(o);
    n = [max(nA), max(nQ), max(nB)];
end

function runs = continuous_runs(E)
% [start end] indices (in the concatenated signal) of stretches of cycles that
% were consecutive in the original recording (same trial, touching samples).
    k0 = 1; runs = zeros(0, 2);
    for k = 2:numel(E.cycle_starts) + 1
        brk = k > numel(E.cycle_starts) || ~strcmp(E.trial_id{k}, E.trial_id{k-1}) || ...
            E.orig_start(k) > E.orig_end(k-1) + 1 || E.cycle_starts(k) ~= E.cycle_ends(k-1) + 1;
        if brk
            runs(end+1, :) = [E.cycle_starts(k0), E.cycle_ends(k-1)]; %#ok<AGROW>
            k0 = k;
        end
    end
end

function g = hp_db(f, fc, n)
% Butterworth high-pass power gain in dB.
    r = (f(:) / fc) .^ (2 * n);
    g = 10 * log10(r ./ (1 + r));
end

function [best, T] = fit_highpass(f, y, range)
% Grid search over order and corner; passband level by least squares.
    m = f >= range(1) & f <= range(2) & isfinite(y);
    rows = {};
    for n = [1 2 4]
        for fc = 5:0.25:25
            h = hp_db(f(m), fc, n);
            A = mean(y(m) - h);
            r = y(m) - (A + h);
            rows(end+1, :) = {n, fc, A, sqrt(mean(r.^2))}; %#ok<AGROW>
        end
    end
    T = cell2table(rows, 'VariableNames', {'order','corner_Hz','passband_dB','rmse_dB'});
    [~, k] = min(T.rmse_dB);
    best = table2struct(T(k, :));
end
