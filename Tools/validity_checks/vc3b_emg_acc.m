% VC3B_EMG_ACC  Validity check 3 (read-only): EMG-accelerometer coherence of
% TAprox and TAdist (each with the accelerometer of its own Delsys sensor)
% over the gait cycle, on the cycles the statistics use (FULL dataset, 10
% equalized cycles per leg, from vc3a), and the native rate of the ACC stream.
%
% Computed like s4_artifact (Tools/delsys_bandwidth_check): raw C3D channels
% decimated to 500 Hz, Morlet transform (stage g wave number and resolution,
% 20-60 Hz) per trial, cycles resampled to 1000 points, spectra summed over
% the leg's cycles, coherence = |Sxy|^2/(Sxx Syy). Surrogate: EMG cycle k
% with ACC cycle k+1 (within the leg's 10 cycles, circular).
% ACC rate: runs of identical consecutive samples in the 2000 Hz channel (none:
% Vicon interpolates; the bandwidth is checked by vc3c_acc_bandwidth instead).
%
% Reads   Results/validity_checks/vc3_activity/EQUALIZED_CYCLES.csv, the C3D files,
%         stage a RAW_CYCLES_CONCAT files (trial -> C3D file)
% Writes  Results/validity_checks/vc3_activity/EMG_ACC_*.csv/.mat/.png

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'validity_checks', 'vc3_activity');
diary(fullfile(outDir, 'vc3b.log')); diary on

o = detectImportOptions(fullfile(outDir, 'EQUALIZED_CYCLES.csv'), 'TextType', 'string');
o = setvartype(o, {'trial_id','subject','condition','leg','pair_name','muscle1','muscle2'}, 'string');
CY = readtable(fullfile(outDir, 'EQUALIZED_CYCLES.csv'), o);
CY = CY(CY.pair_name == "TAprox_TAdist", :);

fsD = 500; nT = C.g_coherence.params.n_interp_time; tp = linspace(0, 100, nT);
Args = WaveletParameters(20, 60, C.g_coherence.params.Resolution, C.shared_wavelet.WaveNumber, fsD);
[~, period] = wavelet(zeros(4 * fsD, 1), Args.DT, Args.Pad, Args.DJ, Args.S0, Args.J1, Args.Mother, Args.Cycles);
freq = 1 ./ period(:);
c3d = containers.Map('KeyType', 'char', 'ValueType', 'char');
Fc = dir(fullfile(C.paths.data_dir, '**', '*.c3d'));
for k = 1:numel(Fc), c3d(Fc(k).name) = fullfile(Fc(k).folder, Fc(k).name); end
Wp = C.physio.phase_windows_pct.TAprox_TAdist;
poi = tp >= Wp.start_pct | tp <= Wp.end_pct; win = tp >= 45 & tp <= 55; rest = ~poi & ~win;
fsets = {[20 30], [31 37], [38 60]};

rows = {}; rateRows = {}; rawRows = {}; MAPS = struct([]);
[bR, aR] = butter(4, [20 60] / (fsD / 2), 'bandpass');
for subj = unique(CY.subject)'
    R = load(fullfile(C.paths.raw_dir, subj + "_RAW_CYCLES_CONCAT.mat"), 'RAW_MARKERS');
    for cond = unique(CY.condition(CY.subject == subj))'
        files = trial_files(R.RAW_MARKERS.(subj).(cond));
        cs = CY(CY.subject == subj & CY.condition == cond, :);
        A = struct();   % accumulators per leg x muscle x axis
        for tr = unique(cs.trial_id)'
            f = files.source_file(files.trial_id == tr);
            if isempty(f) || ~isKey(c3d, char(f(1))), warning('no C3D for %s %s %s', subj, cond, tr); continue; end
            acq = btkReadAcquisition(c3d(char(f(1)))); an = btkGetAnalogs(acq); fsA = btkGetAnalogFrequency(acq); btkCloseAcquisition(acq);
            map = resolve_emg_channel_mapping(an, C, subj, cond_file(cond), tr, {});
            % raw recording, whole trial: zero-lag correlation and cross-spectrum phase of the two pairs, 20-60 Hz
            for leg = ["left" "right"]
                for pr = {["EMG_TAprox", "EMG_TAdist"], ["EMG_SOL", "EMG_GM"]}
                    mm = pr{1};
                    if ~isfield(map, leg) || ~all(isfield(map.(leg), mm)) || ~all(isfield(an, string({map.(leg).(mm(1)), map.(leg).(mm(2))}))), continue; end
                    x1 = filtfilt(bR, aR, decimate(double(an.(map.(leg).(mm(1)))), round(fsA / fsD)));
                    x2 = filtfilt(bR, aR, decimate(double(an.(map.(leg).(mm(2)))), round(fsA / fsD)));
                    if std(x1) == 0 || std(x2) == 0, continue; end
                    [Pxy, fP] = cpsd(x1, x2, hamming(fsD), fsD / 2, 2 * fsD, fsD);
                    Cxy = mscohere(x1, x2, hamming(fsD), fsD / 2, 2 * fsD, fsD);
                    sb = fP >= 20 & fP <= 60;
                    [r, lg] = xcorr(x1 - mean(x1), x2 - mean(x2), round(0.010 * fsD), 'coeff'); [~, ipk] = max(abs(r));
                    rawRows(end+1, :) = {subj, string(C.groups(char(subj))), cond, tr, leg, erase(mm(1), "EMG_") + "_" + erase(mm(2), "EMG_"), ...
                        r(lg == 0), 1000 * lg(ipk) / fsD, r(ipk), rad2deg(angle(sum(Pxy(sb)))), mean(Cxy(sb))}; %#ok<SAGROW>
                end
            end
            for leg = unique(cs.leg(cs.trial_id == tr))'
                cyc = cs(cs.trial_id == tr & cs.leg == leg, :);
                for m = ["EMG_TAprox", "EMG_TAdist"]
                    if ~isfield(map.(leg), m), continue; end
                    ch = map.(leg).(m); nS = regexp(ch, '^Sensor_(\d+)_EMG\d+$', 'tokens', 'once');
                    if isempty(nS), continue; end
                    accCh = "Sensor_" + nS{1} + "_ACC" + ["X" "Y" "Z"] + nS{1};
                    if ~all(isfield(an, accCh)), continue; end
                    y0 = double(an.(accCh(1)));
                    rl = diff([0; find(diff(y0) ~= 0); numel(y0)]);
                    rateRows(end+1, :) = {subj, cond, tr, leg, m, fsA, mean(diff(y0) == 0), median(rl), fsA / mean(rl)}; %#ok<SAGROW>
                    Wx = transform(decimate(double(an.(ch)), round(fsA / fsD)), Args);
                    for a = 1:3
                        Wy = transform(decimate(double(an.(accCh(a))), round(fsA / fsD)), Args);
                        key = matlab.lang.makeValidName(leg + "_" + m + "_" + a);
                        if ~isfield(A, key), A.(key) = struct('leg', leg, 'muscle', m, 'axis', a, 'X', complex(zeros(numel(freq), nT, 0)), 'Y', complex(zeros(numel(freq), nT, 0))); end
                        for k = 1:height(cyc)
                            idx = round(linspace(max(1, round(cyc.orig_start(k) * fsD / fsA)), min(size(Wx, 2), round(cyc.orig_end(k) * fsD / fsA)), nT));
                            A.(key).X(:, :, end+1) = Wx(:, idx); A.(key).Y(:, :, end+1) = Wy(:, idx);
                        end
                    end
                end
            end
        end
        for key = string(fieldnames(A))'
            E = A.(key); X = E.X; Y = E.Y; n = size(X, 3);
            if n < 3, continue; end
            coh = cohmap(X, Y); sur = cohmap(X, Y(:, :, [2:n 1]));
            r = {subj, string(C.groups(char(subj))), cond, E.leg, erase(E.muscle, "EMG_"), E.axis, n};
            for fr = fsets
                fm = freq >= fr{1}(1) & freq <= fr{1}(2);
                r = [r, {mean(coh(fm, win), 'all', 'omitnan'), mean(coh(fm, poi), 'all', 'omitnan'), mean(coh(fm, rest), 'all', 'omitnan'), ...
                    mean(sur(fm, win), 'all', 'omitnan'), mean(sur(fm, poi), 'all', 'omitnan')}]; %#ok<AGROW>
            end
            rows(end+1, :) = r; %#ok<SAGROW>
            M = struct('subject', subj, 'age', string(C.groups(char(subj))), 'cond', cond, 'leg', E.leg, 'muscle', erase(E.muscle, "EMG_"), ...
                'axis', E.axis, 'coh', single(coh), 'sur', single(sur));
            if isempty(MAPS), MAPS = M; else, MAPS(end+1) = M; end %#ok<AGROW>
        end
    end
    fprintf('  %s done\n', subj);
end
v = {'subject','age_group','condition','leg','muscle','axis','n_cycles'};
for fr = ["20_30", "31_37", "38_60"]
    v = [v, "f" + fr + ["_win45_55", "_poi", "_rest", "_surr_win45_55", "_surr_poi"]]; %#ok<AGROW>
end
T = cell2table(rows, 'VariableNames', cellstr(v));
RT = cell2table(rateRows, 'VariableNames', {'subject','condition','trial_id','leg','muscle','fs_analog','frac_repeated_samples','median_run_length','implied_rate_Hz'});
writetable(T, fullfile(outDir, 'EMG_ACC_COHERENCE_PER_LEG_AXIS.csv'));
writetable(RT, fullfile(outDir, 'ACC_NATIVE_RATE.csv'));
save(fullfile(outDir, 'EMG_ACC_MAPS.mat'), 'MAPS', 'freq', 'tp', '-v7.3');
RW = cell2table(rawRows, 'VariableNames', {'subject','age_group','condition','trial_id','leg','pair_name', ...
    'r0_20_60','peak_lag_ms','peak_r','phase_20_60_deg','msc_20_60'});
RW = unique(RW, 'rows');
writetable(RW, fullfile(outDir, 'RAW_C3D_PAIR_SIGN.csv'));
RWs = groupsummary(RW, {'pair_name','age_group'}, {'median', @(x) mean(x < 0)}, {'r0_20_60'});
RWp = groupsummary(RW, {'pair_name','age_group'}, {@(x) mean(abs(x) <= 1), @(x) median(x)}, {'peak_lag_ms'});
RWa = groupsummary(RW, {'pair_name','age_group'}, {@(x) mean(abs(x) > 135), @(x) rad2deg(angle(mean(exp(1i * deg2rad(x)))))}, {'phase_20_60_deg'});
fprintf('\nRaw C3D (whole trials, 20-60 Hz), per pair x age group:\n');
disp(join(join(RWs, RWp, 'Keys', {'pair_name','age_group'}), RWa, 'Keys', {'pair_name','age_group'}));
fprintf('\nACC native rate: median implied %.2f Hz (IQR %.2f-%.2f), repeated samples %.3f, %d channel-trials\n', ...
    median(RT.implied_rate_Hz), prctile(RT.implied_rate_Hz, 25), prctile(RT.implied_rate_Hz, 75), median(RT.frac_repeated_samples), height(RT));

% max over the three axes per leg x muscle, then legs/surfaces within participant, then group
num = T.Properties.VariableNames(8:end);
Tm = groupsummary(T, {'subject','age_group','condition','leg','muscle'}, 'max', num);
Tm.Properties.VariableNames = regexprep(Tm.Properties.VariableNames, '^max_', '');
Sp = groupsummary(Tm, {'subject','age_group','muscle'}, 'mean', num);
Sp.Properties.VariableNames = regexprep(Sp.Properties.VariableNames, '^mean_', '');
Sp.age_group = categorical(Sp.age_group, C.plotting.age_order, 'Ordinal', true);
GS = groupsummary(Sp, {'muscle','age_group'}, 'median', num);
GS.Properties.VariableNames = regexprep(GS.Properties.VariableNames, '^median_', '');
disp(GS); writetable(GS, fullfile(outDir, 'EMG_ACC_BY_AGE_GROUP.csv'));

% figure: EMG-ACC coherence over the cycle (max axis), 20-37 Hz, per age group; surrogate dashed
ST = vc_style(); ages = string(C.plotting.age_order);
f = figure('Visible', 'off', 'Color', 'w', 'Position', [50 50 1300 1000]);
tl = tiledlayout(f, 3, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for fr = {[20 30], [31 37], [38 60]}
    fm = freq >= fr{1}(1) & freq <= fr{1}(2);
    for m = ["TAprox", "TAdist"]
        ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on'); ax.GridColor = ST.grid;
        patch(ax, [45 55 55 45], [0 0 0.4 0.4], [0.5 0.5 0.5], 'FaceAlpha', 0.12, 'EdgeColor', 'none', 'HandleVisibility', 'off');
        for ia = 1:numel(ages)
            [y, ys] = group_profile(MAPS, ages(ia), m, fm);
            plot(ax, tp, y, '-', 'Color', ST.age_cols(ia, :), 'LineWidth', 2, 'DisplayName', ages(ia));
            plot(ax, tp, ys, '--', 'Color', ST.age_cols(ia, :), 'LineWidth', 1, 'HandleVisibility', 'off');
        end
        ylim(ax, [0 0.4]); xlim(ax, [0 100]); xlabel(ax, '% gait cycle'); ylabel(ax, 'EMG-ACC coherence (max axis)');
        title(ax, sprintf('%s EMG vs own ACC, %d-%d Hz', m, fr{1}), 'FontWeight', 'normal');
        if m == "TAdist" && fr{1}(1) == 20, legend(ax, 'Location', 'northeast'); end
    end
end
title(tl, {'EMG-accelerometer coherence on the statistics'' cycles (10 per leg); dashed: surrogate (EMG cycle k, ACC cycle k+1); shaded: 45-55%', ...
    'ACC power at 38-60 Hz is ~24 dB below 10-30 Hz (vc3c_acc_bandwidth)'}, 'FontSize', 11);
exportgraphics(f, fullfile(outDir, 'EMG_ACC_PROFILES.png'), 'Resolution', 130); close(f);
diary off

% ---------------------------------------------------------------------------

function c = cond_file(cond)
    c = cond; if cond == "Flat", c = "Plat"; end
end

function T = trial_files(M)
% trial id and C3D file name of every trial stage a stored markers for (as in s4_artifact)
    rows = {};
    for leg = intersect(string(fieldnames(M))', ["left" "right"])
        for tf = string(fieldnames(M.(leg)))'
            rows(end+1, :) = {erase(tf, "trial_"), string(M.(leg).(tf).source_file)}; %#ok<AGROW>
        end
    end
    T = unique(cell2table(rows, 'VariableNames', {'trial_id','source_file'}), 'rows');
    T.trial_id = string(T.trial_id);
end

function W = transform(x, Args)
% Morlet transform, NaN outside the cone of influence (as in s4_artifact)
    [W, period, ~, coi] = wavelet(x - mean(x), Args.DT, Args.Pad, Args.DJ, Args.S0, Args.J1, Args.Mother, Args.Cycles);
    W(period(:) > coi(:)') = NaN;
end

function c = cohmap(X, Y)
    ok = isfinite(X) & isfinite(Y); X(~ok) = 0; Y(~ok) = 0;
    c = abs(sum(X .* conj(Y), 3)).^2 ./ (sum(abs(X).^2, 3) .* sum(abs(Y).^2, 3));
end

function [y, ys] = group_profile(MAPS, age, m, fm)
% per leg x muscle: max over axes; then mean over legs/surfaces per participant; then mean over participants
    sel = find(string({MAPS.age}) == age & string({MAPS.muscle}) == m);
    key = string({MAPS(sel).subject}) + "|" + string({MAPS(sel).cond}) + "|" + string({MAPS(sel).leg});
    [u, ~, g] = unique(key); subj = extractBefore(u, "|");
    P = zeros(numel(u), size(MAPS(1).coh, 2)); Ps = P;
    for i = 1:numel(u)
        Mi = MAPS(sel(g == i));
        P(i, :) = max(cell2mat(arrayfun(@(e) mean(e.coh(fm, :), 1, 'omitnan'), Mi(:), 'UniformOutput', false)), [], 1);
        Ps(i, :) = max(cell2mat(arrayfun(@(e) mean(e.sur(fm, :), 1, 'omitnan'), Mi(:), 'UniformOutput', false)), [], 1);
    end
    us = unique(subj); Y = zeros(numel(us), size(P, 2)); Ys = Y;
    for i = 1:numel(us), Y(i, :) = mean(P(subj == us(i), :), 1); Ys(i, :) = mean(Ps(subj == us(i), :), 1); end
    y = mean(Y, 1); ys = mean(Ys, 1);
    if isempty(us), y = nan(1, size(P, 2)); ys = y; end
end
