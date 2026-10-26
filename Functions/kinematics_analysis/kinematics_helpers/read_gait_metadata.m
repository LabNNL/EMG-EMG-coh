function META = read_gait_metadata(csvFile, C)
% One row per participant: subject, age_years, age_group (the code used in
% the data, from C.groups), sex, L0_m (leg length, m).
    M = readtable(csvFile, 'Delimiter', ';', 'TreatAsEmpty', {'NA','NaN',''}, 'TextType', 'string', 'VariableNamingRule', 'preserve');
    META = table(string(M.Participant), M.AgeMonths ./ 12, string(M.Sex), M.L0_m, ...
        'VariableNames', {'subject','age_years','sex','L0_m'});
    META.age_group = strings(height(META), 1);
    for k = 1:height(META)
        if isKey(C.groups, char(META.subject(k)))
            META.age_group(k) = string(C.groups(char(META.subject(k))));
        end
    end
    META = movevars(META, 'age_group', 'After', 'age_years');
end
