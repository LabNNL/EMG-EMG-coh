function m = freq_in_band(freq, lo, hi)
% Logical mask of the frequencies in [lo, hi], edges included, with a small
% tolerance. The wavelet frequency grid comes from 1 ./ period and is not
% exactly integer: 20 Hz is stored as 19.99999996 Hz, so a plain
% freq >= 20 dropped the lower edge of HighBeta [20 30] (fixed 2026-11-28).
% The tolerance (1e-6 Hz) is far below the 1 Hz grid step.
% Accepts freq_in_band(freq, [lo hi]) or freq_in_band(freq, lo, hi).
    if nargin == 2
        hi = lo(2);
        lo = lo(1);
    end
    tol = 1e-6;
    m = freq >= lo - tol & freq <= hi + tol;
end
