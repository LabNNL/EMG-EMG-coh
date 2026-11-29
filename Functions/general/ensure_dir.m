function d = ensure_dir(d)
% ENSURE_DIR  Create folder d (and its parents) if it does not exist; return d.
% Call it just before writing into d, so that switched-off outputs leave no
% empty folders behind (2026-11-28).
    if ~isfolder(d)
        mkdir(d);
    end
end
