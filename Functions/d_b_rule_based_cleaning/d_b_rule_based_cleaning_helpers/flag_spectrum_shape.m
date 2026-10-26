function [status, reasons, M] = flag_spectrum_shape(x, fs, Q)
reasons = strings(0,1);
status  = "PASS";
M = struct();

% High-frequency excess only: on the band-passed signal a low-frequency
% (0-5 Hz) criterion could never fail, so there is none.
x0 = x(~isnan(x));
if numel(x0) < fs
    M.high_over_mid = NaN;
    return;
end

[Ppos, fpos] = signal_psd(x0, fs, Q);

bandpow = @(f1,f2) sum(Ppos(fpos>=f1 & fpos<=f2));
Pmid  = bandpow(Q.band_mid(1),  min(Q.band_mid(2), fs/2-1));
Phigh = bandpow(Q.band_high(1), min(Q.band_high(2), fs/2-1));

if Pmid <= 0
    M.high_over_mid = NaN;
    return;
end

high_over_mid = Phigh / Pmid;
M.high_over_mid = high_over_mid;

if high_over_mid > Q.max_high_over_mid_fail
    if Q.spectrum_fail
        status = "FAIL"; reasons = "weird_spectrum";
    else
        status = "WARN"; reasons = "weird_spectrum_warn";
    end
elseif high_over_mid > Q.max_high_over_mid_warn
    status = "WARN"; reasons = "weird_spectrum_warn";
end
end