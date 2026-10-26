% CHECK_SPECTRAL_QC_FULL_SIGNAL  Signal-level spectral QC of stage d_b: first 10 s vs whole signal (read-only).
%
% Until 2026-10-26, stage d_b screened each concatenated signal for power-line
% noise and an abnormal spectral shape on its first 10 s only, and the shape
% rule included a 0-5 Hz / 10-250 Hz ratio. This computes the metrics four ways:
%   old        first 10 s, one Hann-windowed periodogram, band-passed signal
%              (the former flag_line_noise / flag_spectrum_shape, reproduced below)
%   full       whole signal, Welch PSD (2-s Hann windows, 50% overlap), band-passed signal
%   full_raw   as full, on the signal before the 8-450 Hz band-pass
%   pipeline   the current flag_line_noise / flag_spectrum_shape (should equal full)
% and classifies old, full and full_raw with the d_b thresholds (PASS / WARN / FAIL),
% including the former low-frequency rule.
%
% Reads   mat_preproc_data/<subject>_EMG_PREPROC.mat   (stage b: the signal d_b screens)
%         mat_bursts_data/<subject>_EMG_BURSTS.mat     (stage c: signal_raw)
% Writes  Results/d_b_rule_based_cleaning/spectral_qc_full_signal/S1_SPECTRAL_QC.csv   one row per participant x condition x leg x muscle
%         Results/d_b_rule_based_cleaning/spectral_qc_full_signal/S1_SUMMARY.txt       status counts and every signal that is not PASS

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', 'startup.m'));
C = config_emg();
Q = C.d_rule_based.params;
% the former settings, no longer in the config
OLD.spec_sec = 10;
OLD.band_low = [0 5];
OLD.low_mid_thr = [1.5 2.5];   % warn, fail
outDir = fullfile(C.paths.results_dir, 'd_b_rule_based_cleaning', 'spectral_qc_full_signal');
if ~isfolder(outDir), mkdir(outDir); end
analysed = "EMG_" + ["TAprox", "TAdist", "SOL", "GM"] + "_Concat";
welchSec = 2;

rows = {};
for iP = 1:numel(C.participants.all)
    subj = C.participants.all{iP};
    fp = fullfile(C.paths.preproc_dir, subj + "_EMG_PREPROC.mat");
    fb = fullfile(C.paths.bursts_dir, subj + "_EMG_BURSTS.mat");
    if ~isfile(fp) || ~isfile(fb), fprintf('%s: missing file\n', subj); continue; end
    P = load(fp, 'EMG_PREPROC'); P = P.EMG_PREPROC.(subj);
    B = load(fb, 'BURSTS_DET');  B = B.BURSTS_DET.(subj);
    fprintf('%s\n', subj);
    for cond = reshape(string(C.design.conditions), 1, [])
        if ~isfield(P, cond), continue; end
        for leg = reshape(string(C.design.legs), 1, [])
            if ~isfield(P.(cond), leg), continue; end
            for mf = reshape(string(C.design.muscleFields), 1, [])
                if ~isfield(P.(cond).(leg), mf) || isempty(P.(cond).(leg).(mf).signal), continue; end
                S = P.(cond).(leg).(mf);
                x = S.signal(:); fs = S.fs;
                xr = [];
                if isfield(B, cond) && isfield(B.(cond), leg) && isfield(B.(cond).(leg), mf)
                    xr = B.(cond).(leg).(mf).signal_raw(:);
                end

                old = old_metrics(x, fs, Q, OLD);
                full = welch_metrics(x, fs, Q, OLD, welchSec);
                fullRaw = welch_metrics(xr, fs, Q, OLD, welchSec);
                [~, ~, mL] = flag_line_noise(x, fs, Q);
                [~, ~, mS] = flag_spectrum_shape(x, fs, Q);

                rows(end+1, :) = {string(subj), cond, leg, mf, any(mf == analysed), numel(x) / fs, ...
                    old(1), old(2), old(3), full(1), full(2), full(3), ...
                    fullRaw(1), fullRaw(2), fullRaw(3), mL.line_ratio, mS.high_over_mid}; %#ok<AGROW>
            end
        end
    end
end

T = cell2table(rows, 'VariableNames', {'subject','condition','leg','muscle','analysed','duration_s', ...
    'line_old','low_mid_old','high_mid_old','line_full','low_mid_full','high_mid_full', ...
    'line_full_raw','low_mid_full_raw','high_mid_full_raw','line_pipeline','high_mid_pipeline'});
methods = ["old", "full", "full_raw"];
for v = methods
    T.("status_" + v) = classify(T.("line_" + v), T.("low_mid_" + v), T.("high_mid_" + v), Q, OLD);
end
writetable(T, fullfile(outDir, 'S1_SPECTRAL_QC.csv'));

% summary, to the screen and to S1_SUMMARY.txt
fid = fopen(fullfile(outDir, 'S1_SUMMARY.txt'), 'w');
say(fid, 'Signals: %d (%d of analysed muscles); duration median %.1f s (range %.1f-%.1f)\n\n', ...
    height(T), sum(T.analysed), median(T.duration_s), min(T.duration_s), max(T.duration_s));
for scope = ["analysed", "all"]
    k = T.analysed | scope == "all";
    say(fid, '--- %s muscles ---\n', scope);
    for v = methods
        s = T.("status_" + v)(k);
        say(fid, '  %-9s PASS %4d  WARN %4d  FAIL %4d  NA %d\n', v, ...
            sum(s == "PASS"), sum(s == "WARN"), sum(s == "FAIL"), sum(s == "NA"));
    end
    thr = struct('line', [Q.max_line_ratio_warn, Q.max_line_ratio_fail], 'low_mid', OLD.low_mid_thr, ...
        'high_mid', [Q.max_high_over_mid_warn, Q.max_high_over_mid_fail]);
    for v = ["line", "low_mid", "high_mid"]
        say(fid, '  %-8s max  old %.4f  full %.4f  full_raw %.4f   (warn %.2f, fail %.2f)\n', v, ...
            max(T.(v + "_old")(k)), max(T.(v + "_full")(k)), max(T.(v + "_full_raw")(k)), thr.(v));
    end
    say(fid, '\n');
end
d = max(abs([T.line_pipeline - T.line_full; T.high_mid_pipeline - T.high_mid_full]), [], 'omitnan');
say(fid, 'Current pipeline vs full: largest difference %.3g\n\n', d);
for v = methods
    bad = T(T.("status_" + v) ~= "PASS", :);
    say(fid, 'Not PASS under "%s": %d (analysed muscles: %d)\n', v, height(bad), sum(bad.analysed));
    for r = 1:height(bad)
        say(fid, '  %s %s %s %s  analysed=%d  %s  (line %.3f, low/mid %.3f, high/mid %.3f)\n', ...
            bad.subject(r), bad.condition(r), bad.leg(r), bad.muscle(r), bad.analysed(r), ...
            bad.("status_" + v)(r), bad.("line_" + v)(r), bad.("low_mid_" + v)(r), bad.("high_mid_" + v)(r));
    end
end
fclose(fid);

% ---------------------------------------------------------------------------

function say(fid, varargin)
    fprintf(varargin{:});
    fprintf(fid, varargin{:});
end

function m = old_metrics(x, fs, Q, OLD)
% [line ratio, low/mid, high/mid] as the former d_b code computed them:
% first OLD.spec_sec seconds, one Hann-windowed periodogram.
    m = nan(1, 3);
    x0 = x(~isnan(x));
    if numel(x0) < fs, return; end
    seg = double(x0(1:min(numel(x0), round(OLD.spec_sec * fs)))); seg = seg - mean(seg);
    nfft = 2^nextpow2(numel(seg));
    w = 0.5 - 0.5*cos(2*pi*(0:numel(seg)-1)'/(numel(seg)-1));
    p = abs(fft(seg .* w, nfft)).^2 / nfft;
    f = (0:nfft-1)' * (fs / nfft);
    half = 1:floor(nfft/2);
    m = band_ratios(p(half), f(half), fs, Q, OLD);
end

function m = welch_metrics(x, fs, Q, OLD, winSec)
% [line ratio, low/mid, high/mid] from a Welch PSD of the whole signal.
    m = nan(1, 3);
    x = double(x(~isnan(x)));
    if numel(x) < winSec * fs, return; end
    x = x - mean(x);
    w = round(winSec * fs);
    [p, f] = pwelch(x, hann(w), floor(w / 2), w, fs);
    m = band_ratios(p, f, fs, Q, OLD);
end

function m = band_ratios(p, f, fs, Q, OLD)
% The band definitions of flag_line_noise and flag_spectrum_shape.
    band = @(f1, f2) sum(p(f >= f1 & f <= min(f2, fs/2 - 1)));
    total = band(10, 450);
    line = 0;
    for fhz = Q.line_hz_candidates
        line = max(line, band(fhz - Q.line_bandwidth_hz, fhz + Q.line_bandwidth_hz) / total);
    end
    mid = band(Q.band_mid(1), Q.band_mid(2));
    m = [line, band(OLD.band_low(1), OLD.band_low(2)) / mid, band(Q.band_high(1), Q.band_high(2)) / mid];
    m(~isfinite(m)) = NaN;
end

function s = classify(line, lowMid, highMid, Q, OLD)
% The d_b rules (with the former low-frequency rule): FAIL if any metric is
% over its fail threshold, WARN if over its warn threshold.
    fail = line > Q.max_line_ratio_fail | lowMid > OLD.low_mid_thr(2) | highMid > Q.max_high_over_mid_fail;
    warn = line > Q.max_line_ratio_warn | lowMid > OLD.low_mid_thr(1) | highMid > Q.max_high_over_mid_warn;
    s = repmat("PASS", numel(line), 1);
    s(warn) = "WARN";
    s(fail) = "FAIL";
    s(isnan(line) | isnan(highMid)) = "NA";
end
