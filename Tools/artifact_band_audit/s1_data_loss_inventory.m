% S1_DATA_LOSS_INVENTORY  Artifact band audit, step 1 (read-only).
%
% How much data the burst QC costs, and which rule costs it. The stage f
% cycle decision is recomputed with stage f's own overlap function
% (check_bad_burst_phase_overlap) under alternative burst-keep rules:
%
%   current       d_b AND d_a (conservative rule, as in the pipeline)
%   no_medfreq    as current, but a burst failing d_b only for medfreq < 20 Hz counts as good
%   db_only       d_b alone (d_a clustering ignored)
%   da_only       d_a alone (d_b rules ignored)
%   no_burst_qc   every detected burst counts as good (upper bound)
%
% The cycle rules themselves are unchanged: a cycle needs a burst, a good
% burst, no bad burst within the wavelet-padded POI, and no flatline. A pair
% cycle needs both muscles; a pair signal needs min_cycles_required cycles.
% "current" must reproduce the stage f tables exactly (checked below).
% Cross-talk exclusion (7 TA signals) is applied later, in stage g, and is not
% counted here.
%
% Reads   Results/bands_<set>/f_cycle_level_qc_and_signal_rebuild/{CYCLE_QC_TABLE,PAIR_CYCLE_QC_TABLE,FINAL_SIGNAL_SUMMARY}.xlsx
%         Results/e_final_burst_qc_combination/csv/FINAL_BURST_QC_summary.csv
% Writes  Results/artifact_band_audit/step1_data_loss/

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
addpath(fullfile(here, '..', 'validity_checks'));   % vc_style
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'artifact_band_audit', 'step1_data_loss');
if ~isfolder(outDir), mkdir(outDir); end
logf = fullfile(outDir, 's1.log');
if isfile(logf), delete(logf); end
diary(logf); diary on
fprintf('s1_data_loss_inventory  %s  band set %s\n', string(datetime('now')), C.analysis.band_set);

%% Inputs
fDir = fullfile(C.paths.band_results_dir, 'f_cycle_level_qc_and_signal_rebuild');
CQ = readtable(fullfile(fDir, 'CYCLE_QC_TABLE.xlsx'), 'TextType', 'string');
PQ = readtable(fullfile(fDir, 'PAIR_CYCLE_QC_TABLE.xlsx'), 'TextType', 'string');
FS = readtable(fullfile(fDir, 'FINAL_SIGNAL_SUMMARY.xlsx'), 'TextType', 'string');
B  = readtable(fullfile(C.paths.results_dir, 'e_final_burst_qc_combination', 'csv', ...
    'FINAL_BURST_QC_summary.csv'), 'TextType', 'string');
tolog = @(v) local_tolog(v);

WCQ = C.f_final_signals.params.wavelet_contamination_qc;
BB  = compute_wavelet_band_boundaries_from_config(WCQ);
minC = C.f_final_signals.params.min_cycles_required;
fs = FS.fs(1);
MASKS = struct('name', {"FULL_HighBeta", "Gamma"}, ...
    'half', {get_overall_contamination_boundary_sec(BB, WCQ), BB.Gamma.coi_half_width_sec + WCQ.extra_buffer_sec});
fprintf('Wavelet padding: FULL/HighBeta %.1f ms, Gamma %.1f ms | min cycles %d | fs %g\n', ...
    1000*MASKS(1).half, 1000*MASKS(2).half, minC, fs);

%% Burst-keep scenarios
rb = tolog(B.rule_based_keep); cg = tolog(B.cluster_good); fk = tolog(B.final_keep);
sigPass = B.signal_rule_based_status == "PASS";
medOnly = B.rule_based_reason == "medfreq";
fprintf('final_keep == d_b & d_a & signal PASS for %d / %d bursts\n', sum(fk == (rb & cg & sigPass)), numel(fk));
SC = struct( ...
    'name',  {"current", "no_medfreq", "db_only", "da_only", "no_burst_qc"}, ...
    'label', {"Actuel (d_b ET d_a)", "Sans la règle medfreq", "d_b seul", "d_a seul", "Aucun rejet de burst"}, ...
    'keep',  {fk, (rb | medOnly) & cg & sigPass, rb & sigPass, cg & sigPass, true(height(B), 1)});
nS = numel(SC); nM = numel(MASKS);

%% Muscle cycles under each scenario
pairs = unique(FS.pair_name, 'stable');
mus2pair = containers.Map();
for p = pairs'
    r = find(FS.pair_name == p, 1);
    mus2pair(char(FS.muscle1(r))) = char(p);
    mus2pair(char(FS.muscle2(r))) = char(p);
end
CQ = CQ(ismember(CQ.muscle, string(keys(mus2pair))), :);
CQ.key = CQ.subject + "|" + CQ.condition + "|" + CQ.leg + "|" + CQ.muscle;
B.key  = B.subject  + "|" + B.condition  + "|" + B.leg  + "|" + B.muscle;
[g, gk] = findgroups(CQ.key);
[~, bg] = ismember(B.key, gk);
flat = contains(CQ.cycle_reason, "flatline");

KEEP = false(height(CQ), nS, nM);
for ig = 1:numel(gk)
    rows = find(g == ig);
    bi = find(bg == ig);
    bs = B.start_idx(bi); be = B.end_idx(bi);
    pairName = mus2pair(char(CQ.muscle(rows(1))));
    for r = rows'
        c1 = CQ.cycle_start_idx(r); c2 = CQ.cycle_end_idx(r);
        ovl = bs <= c2 & be >= c1;
        if ~any(ovl) || flat(r), continue; end          % no burst or flatline: rejected in every scenario
        ovIdx = bi(ovl);
        seg = [max(bs(ovl), c1) - c1 + 1, min(be(ovl), c2) - c1 + 1];
        for s = 1:nS
            k = SC(s).keep(ovIdx);
            if ~any(k), continue; end                    % no good burst
            for m = 1:nM
                flag = false;
                if any(~k)
                    [~, flag] = check_bad_burst_phase_overlap(seg(~k, :), c2 - c1 + 1, fs, pairName, WCQ, MASKS(m).half);
                end
                KEEP(r, s, m) = ~flag;
            end
        end
    end
end
nBad = sum(KEEP(:, 1, 1) ~= tolog(CQ.cycle_keep));
fprintf('CHECK muscle cycles: current scenario differs from CYCLE_QC_TABLE in %d / %d cycles\n', nBad, height(CQ));

%% Pair cycles and pair signals
CQ.ck = CQ.key + "|" + string(CQ.cycle_number);
pk = @(mus) PQ.subject + "|" + PQ.condition + "|" + PQ.leg + "|" + mus + "|" + string(PQ.cycle_number);
[ok1, i1] = ismember(pk(PQ.muscle1), CQ.ck);
[ok2, i2] = ismember(pk(PQ.muscle2), CQ.ck);
assert(all(ok1 & ok2), 'pair cycles without a muscle cycle: %d', sum(~(ok1 & ok2)));
PK = KEEP(i1, :, :) & KEEP(i2, :, :);
fprintf('CHECK pair cycles: FULL differs from pair_cycle_keep in %d, Gamma from pair_cycle_keep_gamma in %d (of %d)\n', ...
    sum(PK(:, 1, 1) ~= tolog(PQ.pair_cycle_keep)), sum(PK(:, 1, 2) ~= tolog(PQ.pair_cycle_keep_gamma)), height(PQ));

% QC group of every pair cycle (FULL mask), shared with step 2:
%   kept         kept now
%   rej_da_only  kept if d_a is ignored, not if d_b is ignored
%   rej_db_only  kept if d_b is ignored, not if d_a is ignored
%   rej_either   kept if either rule is ignored
%   rej_both     kept only without any burst rejection
%   rej_other    rejected in every scenario (no burst or flatline in a muscle)
fprintf('CHECK pair cycle bounds: muscle1 = muscle2 = pair table in %d / %d pair cycles\n', ...
    sum(CQ.cycle_start_idx(i1) == PQ.cycle_start_idx & CQ.cycle_start_idx(i2) == PQ.cycle_start_idx & ...
        CQ.cycle_end_idx(i1) == PQ.cycle_end_idx & CQ.cycle_end_idx(i2) == PQ.cycle_end_idx), height(PQ));
iS = @(name) find([SC.name] == name);
k0 = PK(:, iS("current"), 1); kDb = PK(:, iS("db_only"), 1); kDa = PK(:, iS("da_only"), 1); kAll = PK(:, iS("no_burst_qc"), 1);
grp = repmat("rej_other", height(PQ), 1);
grp(~k0 & kAll) = "rej_both";
grp(~k0 & kDb & kDa) = "rej_either";
grp(~k0 & kDb & ~kDa) = "rej_da_only";
grp(~k0 & kDa & ~kDb) = "rej_db_only";
grp(k0) = "kept";
G = PQ(:, {'subject', 'condition', 'leg', 'pair_name', 'muscle1', 'muscle2', 'cycle_number', 'cycle_start_idx', 'cycle_end_idx'});
G.qc_group = grp;
for s = 1:nS
    G.("keep_" + SC(s).name) = PK(:, s, 1);
end
writetable(G, fullfile(outDir, 'S1_PAIR_CYCLE_GROUPS.csv'));
fprintf('\n== Pair cycles by QC group (FULL) ==\n');
disp(groupsummary(G, {'pair_name', 'qc_group'}));

PQ.sk = PQ.subject + "|" + PQ.condition + "|" + PQ.leg + "|" + PQ.pair_name;
FS.sk = FS.subject + "|" + FS.condition + "|" + FS.leg + "|" + FS.pair_name;
[gs, sk] = findgroups(PQ.sk);
[inPQ, ia] = ismember(FS.sk, sk);
NV = zeros(height(FS), nS, nM);
for s = 1:nS
    for m = 1:nM
        v = splitapply(@sum, PK(:, s, m), gs);
        NV(inPQ, s, m) = v(ia(inPQ));
    end
end
INC = NV >= minC;
fprintf('CHECK pair signals: n_valid differs from FINAL_SIGNAL_SUMMARY in %d, included in %d (of %d)\n', ...
    sum(NV(:, 1, 1) ~= FS.n_valid_cycles), sum(INC(:, 1, 1) ~= tolog(FS.included_for_analysis)), height(FS));

%% Summaries
ageOrder = ["JeunesEnfants", "Enfants", "Adolescents", "Adultes"];
ages = [ageOrder(ismember(ageOrder, unique(FS.age_group))), setdiff(unique(FS.age_group), ageOrder)'];
nAge = numel(ages);

% Pair signals and participants per scenario x mask x pair x age group
rows = {};
for m = 1:nM
    for s = 1:nS
        for p = pairs'
            for a = [ages, "ALL"]
                sel = FS.pair_name == p & (a == "ALL" | FS.age_group == a);
                inc = sel & INC(:, s, m);
                cells = unique(FS.subject(inc) + "|" + FS.condition(inc));
                rows(end+1, :) = {MASKS(m).name, SC(s).name, p, a, sum(sel), sum(inc), ...
                    numel(unique(FS.subject(sel))), numel(unique(FS.subject(inc))), numel(cells), ...
                    sum(PK(PQ.pair_name == p & ismember(PQ.sk, FS.sk(sel)), s, m))}; %#ok<AGROW>
            end
        end
    end
end
T1 = cell2table(rows, 'VariableNames', {'mask', 'scenario', 'pair', 'age_group', 'n_signals', 'n_included', ...
    'n_participants', 'n_participants_included', 'n_subject_condition_cells', 'n_pair_cycles_kept'});
writetable(T1, fullfile(outDir, 'S1_SIGNALS_BY_SCENARIO.csv'));

% Where the current rejections come from: muscle cycles rejected now, and
% whether each alternative rule would keep them (FULL mask)
rej = ~KEEP(:, 1, 1);
reason = strings(height(CQ), 1);
reason(~rej) = "kept";
reason(rej & contains(CQ.cycle_reason, "flatline")) = "flatline";
reason(rej & contains(CQ.cycle_reason, "no_burst_detected") & reason == "") = "no_burst";
reason(rej & reason == "" & contains(CQ.cycle_reason, "no_good_burst") & ~contains(CQ.cycle_reason, "phase_of_interest")) = "no_good_burst_only";
reason(rej & reason == "") = "bad_burst_near_POI";
rows = {};
for mus = unique(CQ.muscle)'
    sel = CQ.muscle == mus;
    r = {mus, sum(sel), sum(sel & ~rej), sum(sel & reason == "bad_burst_near_POI"), ...
        sum(sel & reason == "no_good_burst_only"), sum(sel & reason == "no_burst"), sum(sel & reason == "flatline")};
    for s = 2:nS
        r{end+1} = sum(sel & rej & KEEP(:, s, 1)); %#ok<AGROW>
    end
    rows(end+1, :) = r; %#ok<AGROW>
end
T2 = cell2table(rows, 'VariableNames', [{'muscle', 'n_cycles', 'n_kept', 'rej_bad_burst_near_POI', ...
    'rej_no_good_burst_only', 'rej_no_burst', 'rej_flatline'}, cellstr("rescued_by_" + [SC(2:end).name])]);
writetable(T2, fullfile(outDir, 'S1_MUSCLE_CYCLE_REJECTIONS.csv'));

% Excluded signals that are close to the threshold (current, FULL)
rows = {};
for p = pairs'
    for a = ages
        sel = FS.pair_name == p & FS.age_group == a & ~INC(:, 1, 1);
        nv = NV(sel, 1, 1);
        rows(end+1, :) = {p, a, sum(sel), sum(nv == 0), sum(nv >= 1 & nv <= 4), sum(nv >= 5 & nv <= 9)}; %#ok<AGROW>
    end
end
T3 = cell2table(rows, 'VariableNames', {'pair', 'age_group', 'n_excluded', 'n_valid_0', 'n_valid_1_4', 'n_valid_5_9'});
writetable(T3, fullfile(outDir, 'S1_EXCLUDED_NEAR_THRESHOLD.csv'));

% Per-signal detail
D = FS(:, {'subject', 'age_group', 'condition', 'leg', 'pair_name', 'n_cycles_total'});
for s = 1:nS
    D.("n_valid_" + SC(s).name) = NV(:, s, 1);
    D.("n_valid_gamma_" + SC(s).name) = NV(:, s, 2);
end
writetable(D, fullfile(outDir, 'S1_SIGNAL_DETAIL.csv'));

%% Print
fprintf('\n== Pair signals included (FULL/HighBeta mask) ==\n');
disp(T1(T1.mask == "FULL_HighBeta" & T1.age_group == "ALL", :));
fprintf('\n== Pair signals included (Gamma mask) ==\n');
disp(T1(T1.mask == "Gamma" & T1.age_group == "ALL", :));
fprintf('\n== By age group, FULL mask ==\n');
disp(unstack(T1(T1.mask == "FULL_HighBeta" & T1.age_group ~= "ALL", {'scenario', 'pair', 'age_group', 'n_included'}), ...
    'n_included', 'scenario'));
fprintf('\n== Muscle cycles rejected now, and rescued by each alternative (FULL) ==\n');
disp(T2);
fprintf('\n== Excluded pair signals by number of valid cycles (current, FULL) ==\n');
disp(T3);

%% Figure: included pair signals per scenario, by age group (FULL mask)
S = vc_style();
f = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1100 430]);
tl = tiledlayout(f, 1, numel(pairs), 'TileSpacing', 'compact', 'Padding', 'compact');
for ip = 1:numel(pairs)
    ax = nexttile(tl); hold(ax, 'on');
    Y = zeros(nS, nAge);
    for s = 1:nS
        for ia2 = 1:nAge
            Y(s, ia2) = T1.n_included(T1.mask == "FULL_HighBeta" & T1.scenario == SC(s).name & ...
                T1.pair == pairs(ip) & T1.age_group == ages(ia2));
        end
    end
    hb = bar(ax, Y, 'stacked', 'EdgeColor', 'none');
    for ia2 = 1:nAge, hb(ia2).FaceColor = S.age_cols(min(ia2, 4), :); end
    nTot = T1.n_signals(T1.mask == "FULL_HighBeta" & T1.scenario == "current" & T1.pair == pairs(ip) & T1.age_group == "ALL");
    yline(ax, nTot, '--', sprintf('%d signaux au total', nTot), 'Color', S.ink, 'LabelHorizontalAlignment', 'left');
    for s = 1:nS
        text(ax, s, sum(Y(s, :)) + 4, string(sum(Y(s, :))), 'HorizontalAlignment', 'center', 'Color', S.ink);
    end
    set(ax, 'XTick', 1:nS, 'XTickLabel', [SC.label], 'XTickLabelRotation', 20, 'XColor', S.ink, 'YColor', S.ink);
    ax.YGrid = 'on'; ax.GridColor = S.grid; ylim(ax, [0 nTot * 1.12]);
    title(ax, strrep(pairs(ip), '_', '–'), 'Color', S.ink);
    ylabel(ax, sprintf('Signaux de paire avec ≥ %d cycles', minC));
end
legend(hb, ages, 'Location', 'northoutside', 'Orientation', 'horizontal', 'Box', 'off');
exportgraphics(f, fullfile(outDir, 'S1_INCLUDED_SIGNALS_BY_SCENARIO.png'), 'Resolution', 150);
close(f);

fprintf('\nDone. Outputs in %s\n', outDir);
diary off

function v = local_tolog(v)
    if isstring(v) || iscellstr(v)
        v = lower(string(v)) == "true" | string(v) == "1";
    else
        v = logical(v);
    end
end
