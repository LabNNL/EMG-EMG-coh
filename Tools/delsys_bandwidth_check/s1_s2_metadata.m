% S1_S2_METADATA  Steps 1 and 2 of the Delsys bandwidth check (read-only).
%
% Step 1: every parameter of every C3D file, flattened to "GROUP:PARAM = value",
%         deduplicated, and searched for keywords that could name the sensor
%         mode or bandwidth.
% Step 2: the EMG chain per file and per participant (rate, channel labels,
%         plugin versions, gain/scale/offset, units), to check that the three
%         configuration signatures differ only outside the EMG chain.
%
% Reads   every .c3d under C.paths.data_dir (the files stage a used)
% Writes  Results/acquisition_audit/delsys_bandwidth_check/S1_PARAMETER_VALUES.csv   one row per distinct (parameter, value) with file count
%         Results/acquisition_audit/delsys_bandwidth_check/S1_KEYWORD_HITS.csv       the rows above that match a keyword
%         Results/acquisition_audit/delsys_bandwidth_check/S2_EMG_CHAIN_PER_FILE.csv
%         Results/acquisition_audit/delsys_bandwidth_check/S2_EMG_CHAIN_PER_PARTICIPANT.csv

here = fileparts(mfilename('fullpath'));
run(fullfile(here, '..', '..', 'startup.m'));
C = config_emg();
outDir = fullfile(C.paths.results_dir, 'acquisition_audit', 'delsys_bandwidth_check');
if ~isfolder(outDir), mkdir(outDir); end

F = dir(fullfile(C.paths.data_dir, '**', '*.c3d'));
fprintf('%d C3D files\n', numel(F));

vals = containers.Map('KeyType', 'char', 'ValueType', 'double');   % "param\tvalue" -> n files
chain = cell(numel(F), 1);
for i = 1:numel(F)
    f = fullfile(F(i).folder, F(i).name);
    acq = btkReadAcquisition(f);
    md = btkGetMetaData(acq);
    btkCloseAcquisition(acq);

    seen = containers.Map('KeyType', 'char', 'ValueType', 'logical');
    for g = fieldnames(md.children)'
        grp = md.children.(g{1});
        if ~isstruct(grp.children), continue; end
        for p = fieldnames(grp.children)'
            v = value_strings(grp.children.(p{1}).info.values);
            for k = 1:numel(v)
                key = sprintf('%s:%s\t%s', g{1}, p{1}, v{k});
                if ~isKey(seen, key)
                    seen(key) = true;
                    if isKey(vals, key), vals(key) = vals(key) + 1; else, vals(key) = 1; end
                end
            end
        end
    end
    chain{i} = emg_chain(md, F(i).name, C);
    if mod(i, 250) == 0, fprintf('  %d / %d\n', i, numel(F)); end
end

% ---- step 1 tables
keys = string(vals.keys)';
parts = split(keys, sprintf('\t'));
P = table(parts(:,1), parts(:,2), cell2mat(vals.values)', 'VariableNames', {'parameter','value','n_files'});
P = sortrows(P, {'parameter','value'});
writetable(P, fullfile(outDir, 'S1_PARAMETER_VALUES.csv'));

kw = ["850", "450", "hz", "mode", "bandwidth", "filter", "avanti", "trigno", "\<im\>", "sensor", "emg"];
H = table();
for k = kw
    hit = ~cellfun(@isempty, regexpi(P.parameter + " " + P.value, k, 'once'));
    T = P(hit, :);
    T.keyword = repmat(erase(k, ["\<", "\>"]), height(T), 1);
    H = [H; T]; %#ok<AGROW>
end
writetable(H, fullfile(outDir, 'S1_KEYWORD_HITS.csv'));
fprintf('\nDistinct parameters: %d, distinct (parameter, value) pairs: %d\n', numel(unique(P.parameter)), height(P));
disp(groupsummary(H, 'keyword'));

% ---- step 2 tables
E = vertcat(chain{:});
writetable(E, fullfile(outDir, 'S2_EMG_CHAIN_PER_FILE.csv'));
[g, S] = findgroups(E(:, 'subject'));
S.n_files = splitapply(@numel, E.file, g);
for v = ["nexus_version", "n_analog", "emg_rate", "emg_labels", "emg_plugin", "emg_gain", "emg_scale", "emg_offset", "emg_units"]
    S.(v) = splitapply(@(x) strjoin(unique(string(x)), " | "), E.(v), g);
end
writetable(S, fullfile(outDir, 'S2_EMG_CHAIN_PER_PARTICIPANT.csv'));
fprintf('\nEMG chain, distinct values over all files:\n');
for v = ["nexus_version", "n_analog", "emg_rate", "emg_labels", "emg_plugin", "emg_gain", "emg_scale", "emg_offset", "emg_units"]
    u = unique(string(E.(v)));
    fprintf('  %-14s %d distinct: %s\n', v, numel(u), strjoin(extractBefore(u + "                                                            ", 61), ' || '));
end

% ---------------------------------------------------------------------------

function v = value_strings(x)
% A parameter's value(s) as strings: one per cell entry, or one for a numeric array.
    if iscell(x)
        v = cellfun(@(s) strtrim(char(string(s))), x(:), 'UniformOutput', false);
        v = unique(v);
    elseif isnumeric(x) || islogical(x)
        if numel(x) > 20
            v = {sprintf('numeric %s, range %g..%g', mat2str(size(x)), min(x(:)), max(x(:)))};
        else
            v = {mat2str(double(x(:))', 6)};
        end
    else
        v = {strtrim(char(string(x)))};
    end
end

function R = emg_chain(md, file, C)
% The EMG part of the analog configuration of one file.
    A = md.children.ANALOG.children;
    lab = strtrim(string(A.LABELS.info.values(:)));
    des = strtrim(string(A.DESCRIPTIONS.info.values(:)));
    isE = startsWith(des, "Delsys EMG");
    % per-channel parameters can be shorter than the label list; then keep them whole
    pick = @(x) x(isE(1:min(end, numel(x))) | numel(x) ~= numel(lab));
    gain = pick(A.GAIN.info.values(:)); scale = pick(A.SCALE.info.values(:)); offs = pick(A.OFFSET.info.values(:));
    units = pick(strtrim(string(A.UNITS.info.values(:))));
    tok = regexp(file, C.a_extract_raw.input.filename_regex, 'names', 'once');
    subj = ""; if ~isempty(tok), subj = string(tok.subjID); end
    R = table(subj, string(file), ...
        string(strtrim(char(md.children.MANUFACTURER.children.VERSION_LABEL.info.values))), ...
        numel(lab), A.RATE.info.values(1), ...
        strjoin(sort(lab(isE))', ","), strjoin(unique(extractBefore(des(isE), "::"))', ","), ...
        strjoin(string(unique(gain))', ","), strjoin(string(unique(scale))', ","), ...
        strjoin(string(unique(offs))', ","), strjoin(unique(units)', ","), ...
        'VariableNames', {'subject','file','nexus_version','n_analog','emg_rate','emg_labels', ...
        'emg_plugin','emg_gain','emg_scale','emg_offset','emg_units'});
end
