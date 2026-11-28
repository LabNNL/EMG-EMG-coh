function ageYears = get_subject_age_years(subjects, C)
% Age in years (AgeMonths / 12) of each subject, from the participants'
% metadata file, as h_build_tables reads it. NaN where unknown.

    META = readtable(fullfile(C.paths.metadata_dir, 'participants_metadata_EMG.csv'), ...
        'Delimiter', ';', 'TreatAsEmpty', {'NA', 'NaN', ''});
    [ok, i] = ismember(string(subjects), string(META.Participant));
    ageYears = nan(numel(subjects), 1);
    ageYears(ok) = META.AgeMonths(i(ok)) ./ 12;
end
