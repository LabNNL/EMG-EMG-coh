function gait_participant_tables()
% GAIT_PARTICIPANT_TABLES  Participant x condition gait parameters, on all
% cycles and on the cycles kept for each coherence model.
%
% Reads   mat_gait_data/GAIT_CYCLES.mat                                 (gait_extract_cycles)
%         mat_final_paired_signals/bands_<set>/FINAL_PAIRED_SIGNALS_<BAND>.mat   (stage f, what stage g read)
%         mat_raw_EMG_data/<subject>_RAW_CYCLES_CONCAT.mat              (stage a: trial and sample of each cycle)
%         Metadata/participants_metadata_EMG.csv                        (age, sex, leg length L0_m)
% Writes  Results/bands_<set>/gait_parameters/
%           GAIT_PARAMETERS_ALL_CYCLES.csv        (a) every cycle that passed the gait QC
%           GAIT_PARAMETERS_COHERENCE_CYCLES.csv  (b) only the cycles kept for each pair x band
%           GAIT_CYCLE_QC.csv                     cycles dropped by the gait QC, by reason
%           GAIT_COHERENCE_MATCH.csv              kept coherence cycles found among the gait cycles
%         mat_gait_data/bands_<set>/GAIT_TABLES.mat
% Settings  C.gait (config/config_emg.m)
%
% Cycles are averaged within each leg, then the two legs are averaged, as
% for coherence. Variability (CV) is computed per leg over its cycles, needs
% C.gait.params.min_cycles_for_cv cycles, and is then averaged over legs.

    C = config_emg();
    G = C.gait;
    if ~isfolder(G.io.out_dir), mkdir(G.io.out_dir); end

    if ~isfile(G.io.cycles_mat)
        fprintf('No %s yet: extracting the gait cycles from the C3D files first.\n', G.io.cycles_mat);
        gait_extract_cycles();
    end
    L = load(G.io.cycles_mat, 'GAIT_CYCLES');
    GC = L.GAIT_CYCLES;
    GC = GC(~ismember(GC.subject, G.params.exclude_subjects), :);
    META = read_gait_metadata(G.io.metadata_csv, C);

    % per-cycle measures that need the leg length
    GC = innerjoin(GC, META(:, {'subject','L0_m'}), 'Keys', 'subject');
    GC.speed_dimless = GC.speed_mps ./ sqrt(G.params.g .* GC.L0_m);
    GC.stride_length_norm = GC.stride_length_m ./ GC.L0_m;
    GC.step_length_m = (GC.step_length_contra_m + GC.step_length_ipsi_m) / 2;
    GC.step_length_norm = GC.step_length_m ./ GC.L0_m;
    GC.step_asymmetry_pct = 100 * abs(GC.step_length_contra_m - GC.step_length_ipsi_m) ./ GC.step_length_m;
    GC.mfc_m(~ismember(GC.condition, G.params.mfc_conditions)) = NaN;

    QC = groupsummary(GC, {'condition', 'qc_reason'});
    QC.qc_reason(QC.qc_reason == "") = "kept";
    writetable(QC, fullfile(G.io.out_dir, 'GAIT_CYCLE_QC.csv'));
    GCok = GC(GC.qc_ok, :);

    % (a) all cycles
    GAIT_ALL = add_metadata(average_legs(per_leg(GCok, G.params.min_cycles_for_cv)), META);

    % (b) cycles kept for each coherence model
    [keepRows, MATCH] = coherence_cycle_keys(C, G);
    GAIT_COH = table();
    for k = 1:height(MATCH)
        K = keepRows{k};
        if isempty(K), continue; end
        Tk = innerjoin(GCok, K, 'Keys', {'subject','condition','leg','trial_id','hs_sample'});
        if isempty(Tk), continue; end
        A = average_legs(per_leg(Tk, G.params.min_cycles_for_cv));
        A.pair_name = repmat(MATCH.pair_name(k), height(A), 1);
        A.band = repmat(MATCH.band(k), height(A), 1);
        GAIT_COH = [GAIT_COH; A]; %#ok<AGROW>
    end
    GAIT_COH = add_metadata(GAIT_COH, META);
    MATCH = groupsummary(MATCH, {'pair_name','band'}, 'sum', {'n_kept','n_matched','n_matched_qc_ok'});

    writetable(GAIT_ALL, fullfile(G.io.out_dir, 'GAIT_PARAMETERS_ALL_CYCLES.csv'));
    writetable(GAIT_COH, fullfile(G.io.out_dir, 'GAIT_PARAMETERS_COHERENCE_CYCLES.csv'));
    writetable(MATCH, fullfile(G.io.out_dir, 'GAIT_COHERENCE_MATCH.csv'));

    matOut = fullfile(C.paths.mat_dir, 'mat_gait_data', C.paths.band_set_tag, 'GAIT_TABLES.mat');
    if ~isfolder(fileparts(matOut)), mkdir(fileparts(matOut)); end
    save(matOut, 'GAIT_ALL', 'GAIT_COH', 'MATCH', 'QC');

    fprintf('\nGait cycles: %d, kept after QC: %d\n', height(GC), height(GCok));
    disp(QC);
    fprintf('Coherence cycles found among the gait cycles (all / passing gait QC):\n');
    disp(MATCH);
end

% ---------------------------------------------------------------------------

function S = per_leg(T, minCv)
% Means per subject x condition x leg, plus CVs (%) of stride time, stride
% length and step width.
    meanVars = {'stride_time_s','cadence_spm','speed_mps','speed_heel_mps','speed_dimless', ...
        'stride_length_m','stride_length_norm','step_length_m','step_length_norm','step_width_m', ...
        'stance_pct','double_support_pct','mfc_m','step_asymmetry_pct'};
    [g, S] = findgroups(T(:, {'subject','condition','leg'}));
    S.n_cycles = splitapply(@numel, T.stride_time_s, g);
    S.pct_speed_from_heel = splitapply(@(x) 100 * mean(x == "heel"), T.speed_source, g);
    for v = meanVars
        S.(v{1}) = splitapply(@(x) mean(x, 'omitnan'), T.(v{1}), g);
    end
    cv = @(x) cv_pct(x, minCv);
    S.cv_stride_time_pct   = splitapply(cv, T.stride_time_s, g);
    S.cv_stride_length_pct = splitapply(cv, T.stride_length_m, g);
    S.cv_step_width_pct    = splitapply(cv, T.step_width_m, g);
end

function A = average_legs(S)
    keys = {'subject','condition'};
    vars = setdiff(S.Properties.VariableNames, [keys, {'leg','n_cycles'}], 'stable');
    [g, A] = findgroups(S(:, keys));
    A.n_cycles = splitapply(@sum, S.n_cycles, g);
    A.n_legs = splitapply(@numel, S.n_cycles, g);
    for v = vars
        A.(v{1}) = splitapply(@(x) mean(x, 'omitnan'), S.(v{1}), g);
    end
end

function c = cv_pct(x, minN)
    x = x(isfinite(x));
    if numel(x) < minN
        c = NaN;
    else
        c = 100 * std(x) / mean(x);
    end
end

function T = add_metadata(T, META)
    if isempty(T), return; end
    T = innerjoin(META, T, 'Keys', 'subject');
    first = [{'subject','age_years','age_group','sex','L0_m','condition'}, ...
        intersect({'pair_name','band'}, T.Properties.VariableNames, 'stable'), {'n_cycles','n_legs'}];
    T = T(:, [first, setdiff(T.Properties.VariableNames, first, 'stable')]);
    T = sortrows(T, intersect({'pair_name','band','subject','condition'}, T.Properties.VariableNames, 'stable'));
end

function [keepRows, MATCH] = coherence_cycle_keys(C, G)
% For every pair x band: the (subject, condition, leg, trial, heel-strike
% sample) of the cycles kept for coherence in an included signal.
    bands = string(fieldnames(G.io.final_paired_mat_band))';
    pairs = string(C.h_stats.analysis.pairs_to_analyze);
    rawCache = containers.Map();
    L = load(G.io.cycles_mat, 'GAIT_CYCLES');
    gaitKey = L.GAIT_CYCLES.subject + "|" + L.GAIT_CYCLES.condition + "|" + L.GAIT_CYCLES.leg + "|" + ...
        L.GAIT_CYCLES.trial_id + "|" + string(L.GAIT_CYCLES.hs_sample);
    okKey = gaitKey(L.GAIT_CYCLES.qc_ok);

    keepRows = {};
    MATCH = table();
    for band = bands
        varName = "FINAL_PAIRED_SIGNALS_" + upper(band);   % as stage f saves it
        F = load(G.io.final_paired_mat_band.(band), varName);
        FP = F.(varName);
        for pair = pairs
            rows = {};
            for subj = string(fieldnames(FP))'
                for cond = string(fieldnames(FP.(subj)))'
                    for leg = string(fieldnames(FP.(subj).(cond)))'
                        if ~isfield(FP.(subj).(cond).(leg), pair), continue; end
                        P = FP.(subj).(cond).(leg).(pair);
                        if ~isfield(P, 'included_after_crosstalk') || ~P.included_after_crosstalk, continue; end
                        E1 = raw_cycle_entry(rawCache, C.paths.raw_dir, subj, cond, leg, P);
                        keep = find(logical(P.pair_cycle_keep_mask(:)));
                        [ok, k1] = ismember(P.cycle_starts(keep), E1.cycle_starts);
                        keep = keep(ok); k1 = k1(ok);
                        for j = 1:numel(keep)
                            rows(end+1, :) = {subj, cond, leg, string(E1.trial_id{k1(j)}), double(E1.orig_start(k1(j)))}; %#ok<AGROW>
                        end
                    end
                end
            end
            K = cell2table(rows, 'VariableNames', {'subject','condition','leg','trial_id','hs_sample'});
            key = K.subject + "|" + K.condition + "|" + K.leg + "|" + K.trial_id + "|" + string(K.hs_sample);
            keepRows{end+1, 1} = K; %#ok<AGROW>
            MATCH = [MATCH; table(pair, band, height(K), sum(ismember(key, gaitKey)), sum(ismember(key, okKey)), ...
                'VariableNames', {'pair_name','band','n_kept','n_matched','n_matched_qc_ok'})]; %#ok<AGROW>
        end
    end
end

function E1 = raw_cycle_entry(cache, rawDir, subj, cond, leg, P)
% Stage a cycle table (trial_id, orig_start, cycle_starts) of the pair's
% first muscle, cached per subject.
    if ~isKey(cache, char(subj))
        R = load(fullfile(rawDir, subj + "_RAW_CYCLES_CONCAT.mat"), 'CYCLES_SIGNAL_RAW');
        cache(char(subj)) = R.CYCLES_SIGNAL_RAW.(subj);
    end
    S = cache(char(subj));
    field = string(P.muscles{1});
    if ~endsWith(field, "_Concat"), field = field + "_Concat"; end
    E1 = S.(cond).(leg).(field);
end
