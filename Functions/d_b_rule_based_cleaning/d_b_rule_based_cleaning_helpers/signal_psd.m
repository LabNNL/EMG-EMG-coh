function [p, f] = signal_psd(x, fs, Q)
% Welch power spectrum of the whole signal, for the signal-level spectral
% checks (flag_line_noise, flag_spectrum_shape). x: NaNs already removed.
% Hann windows of Q.spec_window_sec (or the whole signal if shorter), 50% overlap.
x = double(x(:)); x = x - mean(x);
w = min(round(Q.spec_window_sec * fs), numel(x));
[p, f] = pwelch(x, hann(w), floor(w / 2), w, fs);
end
