% S4_ARTIFACT  Step 4 of the Delsys bandwidth check (read-only): is 8-20 Hz
% EMG power muscle activity or movement artifact?
%
% 4.1/4.4  Coherence between each analysed EMG channel and the accelerometer
%          of the SAME Delsys sensor (X, Y, Z), 2-60 Hz, computed like the
%          main analysis: Morlet wavelet (wave number 7) per trial, cycles
%          (heel strike to heel strike) resampled to 1000 points, cross- and
%          auto-spectra summed over cycles, coherence = |Sxy|^2/(Sxx Syy).
%          One estimate per participant x condition x leg x muscle, from all
%          trials of that condition, on (a) every cycle (before QC) and
%          (b) the cycles kept for the alpha_beta_gamma ALPHA dataset (after QC).
%          A surrogate pairs EMG cycle k with accelerometer cycle k+1: it keeps
%          what is locked to the gait cycle and removes within-cycle coupling.
%          Signals are decimated to 500 Hz first (both analysed ranges < 60 Hz).
% 4.3      Where in the gait cycle the EMG-EMG coherence sits, from the
%          existing stage g results of the alpha_beta_gamma band set
%          (Coherence_equalized, post-QC), against heel-strike timing and the
%          muscles' burst probability (stage c burst masks).
%
% Reads   the C3D files, stage a cycle tables, stage c bursts, stage f/g outputs
%         of the alpha_beta_gamma set, mat_gait_data/GAIT_CYCLES.mat
% Writes  Results/acquisition_audit/delsys_bandwidth_check/S4_EMG_ACC_COHERENCE.mat/.csv, S4_EMG_ACC.png,
%         Results/acquisition_audit/delsys_bandwidth_check/S4_CYCLE_PROFILES.mat/.csv, S4_CYCLE_PROFILES.png

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'acquisition_audit', 'delsys_bandwidth_check');
if ~isfolder(outDir), mkdir(outDir); end
% the alpha_beta_gamma set's stage f/g outputs, archived since 2026-10-26
abgDir = @(stage) fullfile(C.paths.mat_dir, '_archive_alpha_beta_sets_2026-10', stage, 'bands_alpha_beta_gamma');
muscles = "EMG_" + ["TAprox", "TAdist", "SOL", "GM"];
pairOf = containers.Map({'EMG_TAprox','EMG_TAdist','EMG_SOL','EMG_GM'}, ...
    {'TAprox_TAdist','TAprox_TAdist','SOL_GM','SOL_GM'});
fsD = 500;
Args = WaveletParameters(2, 60, 0.5, C.shared_wavelet.WaveNumber, fsD);
nT = C.g_coherence.params.n_interp_time;

%% ---------------- 4.1 / 4.4: EMG vs accelerometer of the same sensor ----------------
K = load(fullfile(abgDir('mat_final_paired_signals'), 'FINAL_PAIRED_SIGNALS_ALPHA.mat'), 'FINAL_PAIRED_SIGNALS_ALPHA');
FP = K.FINAL_PAIRED_SIGNALS_ALPHA;
c3d = containers.Map('KeyType', 'char', 'ValueType', 'char');
Fc = dir(fullfile(C.paths.data_dir, '**', '*.c3d'));
for k = 1:numel(Fc), c3d(Fc(k).name) = fullfile(Fc(k).folder, Fc(k).name); end

rows = {}; SPEC = struct('pre', [], 'post', [], 'surr', []); PROF = struct('pre', [], 'post', []);
rawFiles = dir(fullfile(C.paths.raw_dir, '*_RAW_CYCLES_CONCAT.mat'));
if exist('ONLY', 'var')   % test run: ONLY = "CTL_41"; s4_artifact
    rawFiles = rawFiles(startsWith({rawFiles.name}, ONLY));
    outDir = fullfile(outDir, 'test'); if ~isfolder(outDir), mkdir(outDir); end
end
for i = 1:numel(rawFiles)
    R = load(fullfile(rawFiles(i).folder, rawFiles(i).name));
    subj = string(fieldnames(R.CYCLES_SIGNAL_RAW));
    for cond = string(fieldnames(R.CYCLES_SIGNAL_RAW.(subj)))'
        acc = struct();   % accumulators per leg.muscle.set
        files = trial_files(R.RAW_MARKERS.(subj).(cond));
        for t = 1:height(files)
            if ~isKey(c3d, char(files.source_file(t))), continue; end
            acq = btkReadAcquisition(c3d(char(files.source_file(t))));
            an = btkGetAnalogs(acq); fsA = btkGetAnalogFrequency(acq);
            btkCloseAcquisition(acq);
            map = resolve_emg_channel_mapping(an, C, subj, cond_file(cond), files.trial_id(t), {});
            for leg = ["left" "right"]
                for m = muscles
                    if ~isfield(map.(leg), m) || ~isfield(R.CYCLES_SIGNAL_RAW.(subj).(cond), leg), continue; end
                    ch = map.(leg).(m);
                    nSens = regexp(ch, '^Sensor_(\d+)_EMG\d+$', 'tokens', 'once');
                    if isempty(nSens) || ~isfield(an, ch), continue; end
                    accCh = "Sensor_" + nSens{1} + "_ACC" + ["X" "Y" "Z"] + nSens{1};
                    if ~all(isfield(an, accCh)), continue; end
                    E = R.CYCLES_SIGNAL_RAW.(subj).(cond).(leg).(m + "_Concat");
                    inTrial = strcmp(E.trial_id, files.trial_id(t));
                    cyc = [E.orig_start(inTrial), E.orig_end(inTrial)];
                    if isempty(cyc), continue; end
                    kept = kept_cycles(FP, subj, cond, leg, pairOf(char(m)), E, files.trial_id(t));
                    x = decimate(double(an.(ch)), round(fsA / fsD));
                    Wx = transform(x, Args);
                    for a = 1:3
                        y = decimate(double(an.(accCh(a))), round(fsA / fsD));
                        Wy = transform(y, Args);
                        acc = accumulate(acc, leg, m, a, Wx, Wy, round(cyc * fsD / fsA), ismember(cyc(:,1), kept), nT);
                    end
                end
            end
        end
        [rows, SPEC, PROF] = finish(acc, subj, cond, rows, SPEC, PROF);
    end
    fprintf('  %s done\n', subj);
end
[~, period] = transform(zeros(4 * fsD, 1), Args); freq = flipud(1 ./ period(:));
T = cell2table(rows, 'VariableNames', {'subject','condition','leg','muscle','axis','n_cycles_pre','n_cycles_post', ...
    'pre_8_12','pre_13_20','pre_20_30','pre_31_60','post_8_12','post_13_20','post_20_30','post_31_60', ...
    'surr_8_12','surr_13_20','surr_20_30','surr_31_60'});
save(fullfile(outDir, 'S4_EMG_ACC_COHERENCE.mat'), 'T', 'SPEC', 'PROF', 'freq');
writetable(T, fullfile(outDir, 'S4_EMG_ACC_COHERENCE.csv'));
S = groupsummary(T, {'muscle'}, 'median', T.Properties.VariableNames(6:end));
disp(S);

%% ---------------- 4.3: where in the cycle the EMG-EMG coherence sits ----------------
prof = struct();
for ds = ["ALPHA", "BETA", "GAMMA"]
    L = load(fullfile(abgDir('mat_coherence_data'), "COHERENCE_RESULTS_" + ds + ".mat"), 'COHERENCE_RESULTS');
    CR = L.COHERENCE_RESULTS;
    for subj = string(fieldnames(CR))'
        if ~startsWith(subj, "CTL"), continue; end
        for cond = string(intersect(fieldnames(CR.(subj)), {'Flat','Medium','High'}))'
            for leg = string(intersect(fieldnames(CR.(subj).(cond)), {'left','right'}))'
                for pair = string(fieldnames(CR.(subj).(cond).(leg)))'
                    Q = CR.(subj).(cond).(leg).(pair);
                    if ~isfield(Q, 'Coherence_equalized') || isempty(Q.Coherence_equalized), continue; end
                    for b = band_rows(ds)
                        sel = Q.Freq >= b.lo & Q.Freq <= b.hi;
                        p = mean(Q.Coherence_equalized(sel, :), 1, 'omitnan');
                        if ~isfield(prof, pair), prof.(pair) = struct(); end
                        if ~isfield(prof.(pair), b.name), prof.(pair).(b.name) = []; end
                        prof.(pair).(b.name)(end+1, :) = p;
                    end
                end
            end
        end
    end
end
burst = burst_profiles(C, muscles, nT);
G = load(C.gait.io.cycles_mat, 'GAIT_CYCLES'); GC = G.GAIT_CYCLES(G.GAIT_CYCLES.qc_ok, :);
contraPct = median(100 * (GC.contra_hs_sample - GC.hs_sample) ./ (GC.next_hs_sample - GC.hs_sample), 'omitnan');
toPct = median(GC.stance_pct, 'omitnan');
tp = linspace(0, 100, nT);
hsProx = exp(-0.5 * (min([abs(tp); abs(tp - 100); abs(tp - contraPct)]) / 5).^2);   % near any heel strike
rowsP = {};
for pair = string(fieldnames(prof))'
    mus = "EMG_" + split(pair, "_");
    co = burst.(mus(1)) .* burst.(mus(2));            % both muscles bursting
    for b = string(fieldnames(prof.(pair)))'
        pr = median(prof.(pair).(b), 1, 'omitnan');
        [~, ipk] = max(pr);
        rowsP(end+1, :) = {pair, b, size(prof.(pair).(b), 1), tp(ipk), corr(pr(:), co(:)), corr(pr(:), hsProx(:))}; %#ok<AGROW>
    end
end
P = cell2table(rowsP, 'VariableNames', {'pair','band','n_signals','peak_percent','r_with_coactivation','r_with_heelstrike_proximity'});
save(fullfile(outDir, 'S4_CYCLE_PROFILES.mat'), 'prof', 'burst', 'contraPct', 'toPct', 'tp');
writetable(P, fullfile(outDir, 'S4_CYCLE_PROFILES.csv'));
disp(P); fprintf('contralateral heel strike at %.1f%%, toe-off at %.1f%% (median)\n', contraPct, toPct);

%% ---------------- figures ----------------
fig = figure('Visible', 'off', 'Color', 'w', 'Units', 'centimeters', 'Position', [2 2 26 14]);
tl = tiledlayout(fig, 2, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for mm = ["TAprox", "TAdist", "SOL", "GM"]
    ax = nexttile(tl); hold(ax, 'on');
    sel = T.muscle == mm;
    for sn = ["pre", "post", "surr"]
        if isempty(SPEC.(sn)), continue; end
        y = median(SPEC.(sn)(:, sel), 2, 'omitnan');
        plot(ax, freq, y, 'LineWidth', 1.4, 'DisplayName', sn);
    end
    xline(ax, [8 12 20], ':', 'HandleVisibility', 'off');
    set(ax, 'XScale', 'log', 'FontSize', 8); xlim(ax, [2 60]); grid(ax, 'on');
    title(ax, mm); xlabel(ax, 'Hz'); ylabel(ax, 'EMG-ACC coherence');
    legend(ax, 'Location', 'northeast', 'FontSize', 7);
end
title(tl, {'Coherence between EMG and the accelerometer of the same sensor (median over participants x conditions x legs x axes)', ...
    'pre = all cycles, post = cycles kept for the Alpha dataset, surr = EMG cycle k with ACC cycle k+1'}, 'FontSize', 9);
exportgraphics(fig, fullfile(outDir, 'S4_EMG_ACC.png'), 'Resolution', 200);

run(fullfile(here, 's4b_cycle_profile_figure.m'));   % the 4.3 figure, from S4_CYCLE_PROFILES.mat

% ---------------------------------------------------------------------------

function c = cond_file(cond)
    c = cond; if cond == "Flat", c = "Plat"; end
end

function T = trial_files(M)
% trial id and C3D file name of every trial stage a stored markers for
    rows = {};
    for leg = intersect(string(fieldnames(M))', ["left" "right"])
        for tf = string(fieldnames(M.(leg)))'
            rows(end+1, :) = {erase(tf, "trial_"), string(M.(leg).(tf).source_file)}; %#ok<AGROW>
        end
    end
    T = unique(cell2table(rows, 'VariableNames', {'trial_id','source_file'}), 'rows');
end

function k = kept_cycles(FP, subj, cond, leg, pair, E, trial)
% orig_start of the cycles of this trial kept for the pair in the ALPHA dataset
    k = [];
    if ~isfield(FP, subj) || ~isfield(FP.(subj), cond) || ~isfield(FP.(subj).(cond), leg) || ...
            ~isfield(FP.(subj).(cond).(leg), pair), return; end
    P = FP.(subj).(cond).(leg).(pair);
    if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk, return; end
    keep = find(logical(P.pair_cycle_keep_mask(:)));
    [ok, k1] = ismember(P.cycle_starts(keep), E.cycle_starts);
    k1 = k1(ok);
    k = E.orig_start(k1(strcmp(E.trial_id(k1), trial)));
end

function [W, period] = transform(x, Args)
% Morlet transform (2-60 Hz), NaN outside the cone of influence.
    [W, period, ~, coi] = wavelet(x - mean(x), Args.DT, Args.Pad, Args.DJ, Args.S0, Args.J1, Args.Mother, Args.Cycles);
    W(period(:) > coi(:)') = NaN;
end

function acc = accumulate(acc, leg, m, a, Wx, Wy, cyc, isKept, nT)
    key = matlab.lang.makeValidName(leg + "_" + m + "_" + a);
    if ~isfield(acc, key)
        z = zeros(size(Wx, 1), nT);
        acc.(key) = struct('leg', leg, 'muscle', m, 'axis', a, 'pre', struct('xy', z, 'xx', z, 'yy', z, 'n', 0), ...
            'post', struct('xy', z, 'xx', z, 'yy', z, 'n', 0), 'surr', struct('xy', z, 'xx', z, 'yy', z, 'n', 0), ...
            'lastY', []);
    end
    A = acc.(key);
    for c = 1:size(cyc, 1)
        idx = round(linspace(max(cyc(c,1), 1), min(cyc(c,2), size(Wx, 2)), nT));
        x = Wx(:, idx); y = Wy(:, idx);
        A.pre = add(A.pre, x, y);
        if isKept(c), A.post = add(A.post, x, y); end
        if ~isempty(A.lastY), A.surr = add(A.surr, x, A.lastY); end   % EMG cycle k, ACC cycle k-1
        A.lastY = y;
    end
    acc.(key) = A;
end

function S = add(S, x, y)
    ok = isfinite(x) & isfinite(y);
    x(~ok) = 0; y(~ok) = 0;
    S.xy = S.xy + x .* conj(y); S.xx = S.xx + abs(x).^2; S.yy = S.yy + abs(y).^2; S.n = S.n + 1;
end

function [rows, SPEC, PROF] = finish(acc, subj, cond, rows, SPEC, PROF)
% Time-averaged coherence spectra and band means per leg x muscle x axis.
    bands = [8 12; 13 20; 20 30; 31 60];
    for key = string(fieldnames(acc))'
        A = acc.(key);
        if A.pre.n < 3, continue; end
        sp = struct();
        for sn = ["pre", "post", "surr"]
            S = A.(sn);
            if S.n < 3, sp.(sn) = nan(size(S.xx, 1), 1); continue; end
            coh = abs(S.xy).^2 ./ (S.xx .* S.yy);
            sp.(sn) = flipud(mean(coh, 2, 'omitnan'));   % ascending frequency
            if sn ~= "surr", PROF.(sn)(:, end+1) = mean(coh, 1, 'omitnan')'; end
        end
        f = band_freq(numel(sp.pre));
        bm = @(v) arrayfun(@(k) mean(v(f >= bands(k,1) & f <= bands(k,2)), 'omitnan'), 1:4);
        rows(end+1, :) = [{subj, cond, A.leg, erase(A.muscle, "EMG_"), A.axis, A.pre.n, A.post.n}, ...
            num2cell(bm(sp.pre)), num2cell(bm(sp.post)), num2cell(bm(sp.surr))]; %#ok<AGROW>
        SPEC.pre(:, end+1) = sp.pre; SPEC.post(:, end+1) = sp.post; SPEC.surr(:, end+1) = sp.surr;
    end
end

function f = band_freq(n)
% The wavelet frequency axis (ascending) for the transform used above.
    persistent F
    if isempty(F) || numel(F) ~= n
        A = WaveletParameters(2, 60, 0.5, 7, 500);
        [~, period] = wavelet(zeros(2000, 1), A.DT, A.Pad, A.DJ, A.S0, A.J1, A.Mother, A.Cycles);
        F = flipud(1 ./ period(:));
    end
    f = F;
end

function B = band_rows(ds)
    switch ds
        case "ALPHA", B = struct('name', "Alpha_8_12", 'lo', 8, 'hi', 12);
        case "BETA",  B = struct('name', {"Beta_13_20", "Beta_20_30"}, 'lo', {13, 20}, 'hi', {20, 30});
        case "GAMMA", B = struct('name', "Gamma_31_60", 'lo', 31, 'hi', 60);
    end
end

function P = burst_profiles(C, muscles, nT)
% Probability that each muscle is inside a detected burst, over the gait cycle.
    acc = struct(); n = struct();
    for m = muscles, acc.(m) = zeros(1, nT); n.(m) = 0; end
    F = dir(fullfile(C.paths.bursts_dir, '*_EMG_BURSTS.mat'));
    for i = 1:numel(F)
        L = load(fullfile(F(i).folder, F(i).name), 'BURSTS_DET');
        subj = string(setdiff(fieldnames(L.BURSTS_DET), {'meta'}));
        D = L.BURSTS_DET.(subj);
        for cond = string(intersect(fieldnames(D), {'Flat','Medium','High'}))'
            for leg = ["left" "right"]
                if ~isfield(D.(cond), leg), continue; end
                for m = muscles
                    if ~isfield(D.(cond).(leg), m + "_Concat"), continue; end
                    E = D.(cond).(leg).(m + "_Concat");
                    for k = 1:numel(E.cycle_starts)
                        idx = round(linspace(E.cycle_starts(k), E.cycle_ends(k), nT));
                        acc.(m) = acc.(m) + double(E.burst_mask(idx))'; n.(m) = n.(m) + 1;
                    end
                end
            end
        end
    end
    for m = muscles, P.(m) = acc.(m) / max(n.(m), 1); end
end
