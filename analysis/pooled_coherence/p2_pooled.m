function p2_pooled(bandSet)
% P2_POOLED  Pooled coherence per age group x surface x pair (step 2).
%
% Pooled coherence = |sum Sxy|^2 / (sum Sxx * sum Syy), sums over participants,
% each participant's spectra already averaged over its 10 cycles and its
% legs (equal weight per participant):
%   - over the normalised gait cycle (nFreq x 1000 map);
%   - over the phase of interest (spectra averaged over the POI first).
% 95% confidence limit 1 - 0.05^(1/(L-1)), L = cycles in the pool (approximate:
% neighbouring wavelet estimates are not independent).
% Surrogate: 1000 pools in which, within every leg of every participant, EMG1
% cycle k is paired with EMG2 cycle d(k), d a random derangement; thresholds
% = 95th percentile per frequency, and of the maximum over frequency.
%
% Reads   mat_data/mat_pooled_coherence/bands_<set>/PARTICIPANT_SPECTRA.mat (p1)
% Writes  mat_data/mat_pooled_coherence/bands_<set>/POOLED.mat
%         analysis/pooled_coherence/out/bands_<set>/POOLED_COUNTS.csv,
%           POOLED_BAND_MEANS.csv, POOLED_SPECTRA.csv

    C = config_emg(bandSet);
    matDir = fullfile(C.paths.mat_dir, 'mat_pooled_coherence', C.paths.band_set_tag);
    outDir = fullfile(fileparts(mfilename('fullpath')), 'out', C.paths.band_set_tag);
    L = load(fullfile(matDir, 'PARTICIPANT_SPECTRA.mat'));
    PART = L.PART; Freq = L.Freq(:);
    nSurr = 1000;
    rs = RandStream('twister', 'Seed', 0);

    grp = strings(numel(PART), 1);
    for i = 1:numel(PART), grp(i) = string(C.groups(char(PART(i).subject))); end
    ages = string(C.plotting.age_order); conds = string(C.plotting.condition_order);
    pairs = string(C.h_stats.analysis.pairs_to_analyze);
    bands = [8 12; 13 20; 20 30; 31 60];
    bands = bands(bands(:, 2) > min(Freq) + 0.5 & bands(:, 1) < max(Freq) - 0.5, :);   % at least partly inside the set's range

    % pooling check: a pool of one participant is that participant's coherence
    one = pool(PART(1), []);
    assert(max(abs(one.coh_poi - PART(1).coh_poi)) < 1e-12, 'Pool of one participant differs from its own coherence');

    POOL = struct([]); counts = {}; bandRows = {}; specRows = {};
    for p = pairs
        for c = conds
            for a = ages
                sel = string({PART.pair_name})' == p & string({PART.condition})' == c & grp == a;
                if ~any(sel), continue; end
                R = pool(PART(sel), rs, nSurr);
                R.pair_name = p; R.condition = c; R.age_group = a;
                if isempty(POOL), POOL = R; else, POOL(end+1) = R; end %#ok<AGROW>
                counts(end+1, :) = {p, c, a, R.n_participants, R.n_legs, 10, R.L, R.CL, ...
                    mean(R.surr_mean), 1 / R.L}; %#ok<AGROW>
                for b = 1:size(bands, 1)
                    m = Freq >= bands(b, 1) & Freq <= bands(b, 2);
                    bandRows(end+1, :) = {p, c, a, sprintf('%g-%g', bands(b, :)), mean(R.coh_poi(m)), R.CL, ...
                        mean(R.surr95(m)), R.surrMax95, mean(R.coh_poi(m) > R.CL), mean(R.coh_poi(m) > R.surr95(m)), ...
                        mean(R.coh_poi(m) > R.surrMax95)}; %#ok<AGROW>
                end
                specRows(end+1, :) = {repmat(p, numel(Freq), 1), repmat(c, numel(Freq), 1), repmat(a, numel(Freq), 1), ...
                    Freq, R.coh_poi, repmat(R.CL, numel(Freq), 1), R.surr95, repmat(R.surrMax95, numel(Freq), 1)}; %#ok<AGROW>
            end
        end
    end
    COUNTS = cell2table(counts, 'VariableNames', {'pair_name','condition','age_group','n_participants','n_legs', ...
        'N_cycles_per_leg','L','CL95','surrogate_mean_coherence','one_over_L'});
    BAND = cell2table(bandRows, 'VariableNames', {'pair_name','condition','age_group','band_Hz','pooled_coherence', ...
        'CL95','surrogate95_mean','surrogate_max95','frac_freq_above_CL','frac_freq_above_surr95','frac_freq_above_surrmax95'});
    SPEC = table(vertcat(specRows{:, 1}), vertcat(specRows{:, 2}), vertcat(specRows{:, 3}), vertcat(specRows{:, 4}), ...
        vertcat(specRows{:, 5}), vertcat(specRows{:, 6}), vertcat(specRows{:, 7}), vertcat(specRows{:, 8}), ...
        'VariableNames', {'pair_name','condition','age_group','freq_Hz','pooled_coherence','CL95','surrogate95','surrogate_max95'});
    writetable(COUNTS, fullfile(outDir, 'POOLED_COUNTS.csv'));
    writetable(BAND, fullfile(outDir, 'POOLED_BAND_MEANS.csv'));
    writetable(SPEC, fullfile(outDir, 'POOLED_SPECTRA.csv'));
    tp = L.tp;
    save(fullfile(matDir, 'POOLED.mat'), 'POOL', 'Freq', 'tp', 'bandSet', '-v7.3');
    disp(COUNTS);
end

% ---------------------------------------------------------------------------

function R = pool(E, rs, nSurr)
% Pooled map and POI spectrum of the participants E; surrogate if rs given.
    R = struct('n_participants', numel(E), 'n_legs', sum([E.n_legs]), 'L', sum([E.L]));
    Sxx = sum(double(cat(3, E.Sxx_map)), 3); Syy = sum(double(cat(3, E.Syy_map)), 3);
    Sxy = sum(double(cat(3, E.Sxy_map)), 3);
    R.coh_map = abs(Sxy).^2 ./ (Sxx .* Syy);
    sxx = sum([E.Sxx_poi], 2); syy = sum([E.Syy_poi], 2); sxy = sum([E.Sxy_poi], 2);
    R.coh_poi = abs(sxy).^2 ./ (sxx .* syy);
    R.CL = 1 - 0.05^(1 / (R.L - 1));
    if isempty(rs), return; end

    % surrogate: re-pair cycles within each leg, average legs, sum participants
    nF = numel(sxy);
    S = zeros(nSurr, nF);
    for b = 1:nSurr
        tot = zeros(nF, 1);
        for i = 1:numel(E)
            legSum = zeros(nF, 1);
            for l = 1:numel(E(i).legs)
                M = E(i).legs(l).Mxy; n = size(M, 1);
                d = derangement(n, rs);
                v = zeros(nF, 1);
                for k = 1:n, v = v + squeeze(M(k, d(k), :)); end
                legSum = legSum + v / n;
            end
            tot = tot + legSum / numel(E(i).legs);
        end
        S(b, :) = (abs(tot).^2 ./ (sxx .* syy))';
    end
    R.surr95 = prctile(S, 95, 1)';
    R.surrMax95 = prctile(max(S, [], 2), 95);
    R.surr_mean = mean(S, 1)';
end

function d = derangement(n, rs)
% Random permutation with no fixed point.
    d = 1:n;
    while any(d == 1:n)
        d = randperm(rs, n);
    end
end
