function [decode_success, decoded_message, rx_info] = lora_subscription_rx(rx_signal, params)
% LORA_SUBSCRIPTION_RX LoRa订阅消息接收机（简化版）
%
% 输入:
%   rx_signal - 接收信号（复基带）
%   params - 配置参数结构体
%
% 输出:
%   decode_success - 解码成功标志
%   decoded_message - 解码消息结构体
%   rx_info - 接收信息
%
% 功能:
%   解调和解码订阅请求LoRa信号
%
% 关联原项目:
%   - 简化自first_project/LoRa_Rx.m
%   - 专门用于订阅消息场景

    %% ==================== 参数提取 ====================
    SF = params.lora.SF;
    BW = params.lora.BW;
    Fs = params.lora.Fs;
    CR = params.lora.CR;
    n_preamble = params.lora.n_preamble;
    
    %% ==================== 初始化输出 ====================
    decode_success = false;
    decoded_message = struct();
    decoded_message.node_id = -1;
    decoded_message.group_id = -1;
    decoded_message.timestamp = 0;
    
    rx_info = struct();
    rx_info.snr_dB = 0;
    rx_info.packet_detected = false;
    rx_info.sync_acquired = false;
    rx_info.n_errors = 0;
    
    %% ==================== 步骤1: 前导码检测 ====================
    [preamble_detected, preamble_end_idx] = detect_preamble(rx_signal, SF, BW, Fs, n_preamble);
    rx_info.packet_detected = preamble_detected;
    
    if ~preamble_detected
        return;
    end
    
    %% ==================== 步骤2: 同步字检测 ====================
    sync_start = preamble_end_idx + 1;
    sync_end = sync_start + 4 * round(Fs * 2^SF / BW) - 1;
    
    if sync_end > length(rx_signal)
        return;
    end
    
    sync_signal = rx_signal(sync_start:sync_end);
    sync_acquired = detect_sync_word(sync_signal, SF, BW, Fs);
    rx_info.sync_acquired = sync_acquired;
    
    if ~sync_acquired
        return;
    end
    
    %% ==================== 步骤3: SNR估计 ====================
    % 使用前导码段估计信号功率，后续段估计噪声
    preamble_len = n_preamble * round(Fs * 2^SF / BW);
    preamble_signal = rx_signal(max(1, preamble_end_idx - preamble_len + 1):preamble_end_idx);
    
    signal_power = mean(abs(preamble_signal).^2);
    noise_power = max(1e-20, var(abs(preamble_signal)));  % 避免除零
    
    rx_info.snr_dB = 10 * log10(signal_power / noise_power);
    
    %% ==================== 步骤4: 有效载荷解调 ====================
    payload_start = sync_end + 1;
    M = 2^SF;
    Ts = M / BW;
    Ns = round(Fs * Ts);
    
    % 估计有效载荷长度
    % 订阅消息约10字节，每字节约2个符号
    estimated_symbols = 30;  % 保守估计
    payload_length = estimated_symbols * Ns;
    
    payload_end = min(payload_start + payload_length - 1, length(rx_signal));
    
    if payload_start >= payload_end
        return;
    end
    
    payload_signal = rx_signal(payload_start:payload_end);
    
    %% ==================== 步骤5: De-chirp解调 ====================
    % 生成本地下啁啾
    t = (0:Ns-1)' / Fs;
    freq_down = -BW / Ts * t + BW/2;
    phase_down = cumtrapz(t, freq_down);
    down_chirp = exp(-1j * 2 * pi * phase_down);
    
    % 解调每个符号
    N_symbols = floor(length(payload_signal) / Ns);
    demod_symbols = zeros(1, N_symbols);
    
    for i = 1:N_symbols
        idx_start = (i-1) * Ns + 1;
        idx_end = i * Ns;
        
        if idx_end > length(payload_signal)
            break;
        end
        
        sym_signal = payload_signal(idx_start:idx_end);
        
        % De-chirp
        dechirped = sym_signal .* down_chirp;
        
        % FFT峰值检测
        fft_result = fft(dechirped);
        [~, peak_idx] = max(abs(fft_result(1:M)));
        
        demod_symbols(i) = peak_idx - 1;
    end
    
    %% ==================== 步骤6: De-Gray ====================
    degray_symbols = lora_degray(demod_symbols);
    
    %% ==================== 步骤7: 解交织 ====================
    deinterleaved = lora_deinterleave(degray_symbols, SF, CR);
    
    %% ==================== 步骤8: De-whiten ====================
    dewhitened = lora_dewhiten(deinterleaved);
    
    %% ==================== 步骤9: Hamming解码 ====================
    decoded_bytes = lora_hamming_decode(dewhitened, CR);
    
    %% ==================== 步骤10: CRC校验 ====================
    if length(decoded_bytes) < 12  % 最小消息长度
        rx_info.n_errors = 100;
        return;
    end
    
    % 提取CRC
    received_crc = decoded_bytes(end);
    calculated_crc = calculate_crc8(decoded_bytes(1:end-1));
    
    if received_crc ~= calculated_crc
        rx_info.n_errors = 1;
        return;
    end
    
    %% ==================== 步骤11: 解析消息 ====================
    try
        msg_type = decoded_bytes(1);
        node_id_low = decoded_bytes(2);
        node_id_high = decoded_bytes(3);
        node_id = node_id_low + node_id_high * 256;
        
        group_id = decoded_bytes(4);
        
        timestamp_low = decoded_bytes(5);
        timestamp_mid1 = decoded_bytes(6);
        timestamp_mid2 = decoded_bytes(7);
        timestamp_high = decoded_bytes(8);
        timestamp = timestamp_low + timestamp_mid1 * 256 + ...
                    timestamp_mid2 * 65536 + timestamp_high * 16777216;
        
        decoded_message.msg_type = msg_type;
        decoded_message.node_id = node_id;
        decoded_message.group_id = group_id;
        decoded_message.timestamp = timestamp;
        
        decode_success = true;
        
    catch
        rx_info.n_errors = 99;
        return;
    end
    
end

%% ==================== 辅助函数 ====================

function [detected, end_idx] = detect_preamble(signal, SF, BW, Fs, n_symbols)
% 前导码检测
    M = 2^SF;
    Ts = M / BW;
    Ns = round(Fs * Ts);
    
    % 生成本地上啁啾
    t = (0:Ns-1)' / Fs;
    freq_up = BW / Ts * t - BW/2;
    phase_up = cumtrapz(t, freq_up);
    up_chirp = exp(-1j * 2 * pi * phase_up);
    
    % 滑动相关检测
    preamble_len = n_symbols * Ns;
    
    if length(signal) < preamble_len
        detected = false;
        end_idx = 0;
        return;
    end
    
    % 简化检测：检查前N个符号的能量分布
    N_check = min(n_symbols * Ns, length(signal));
    check_signal = signal(1:N_check);
    
    % De-chirp后检查FFT峰值
    dechirped = check_signal(1:min(Ns, length(check_signal))) .* up_chirp(1:min(Ns, length(check_signal)));
    fft_result = abs(fft(dechirped, M));
    
    % 如果有明显的峰值，认为检测到前导码
    [max_val, ~] = max(fft_result);
    mean_val = mean(fft_result);
    
    detected = (max_val > 3 * mean_val);
    
    if detected
        end_idx = preamble_len;
    else
        end_idx = 0;
    end
end

function acquired = detect_sync_word(signal, SF, BW, Fs)
% 同步字检测（简化）
    M = 2^SF;
    Ts = M / BW;
    Ns = round(Fs * Ts);
    
    % 简化：检查信号能量
    signal_energy = sum(abs(signal).^2);
    
    acquired = (signal_energy > 0);
end

function degray_symbols = lora_degray(symbols)
% De-Gray映射
    degray_symbols = zeros(1, length(symbols));
    for i = 1:length(symbols)
        sym = symbols(i);
        mask = sym;
        while mask > 0
            mask = bitshift(mask, -1);
            degray_symbols(i) = bitxor(degray_symbols(i), mask);
        end
        degray_symbols(i) = bitxor(sym, degray_symbols(i));
    end
end

function deinterleaved = lora_deinterleave(symbols, SF, CR)
% 解交织
    M = 2^SF;
    
    N_blocks = floor(length(symbols) / (4 + CR));
    deinterleaved = zeros(1, N_blocks * (4 + CR));
    
    for blk = 1:N_blocks
        idx_start = (blk-1) * (4 + CR) + 1;
        idx_end = blk * (4 + CR);
        
        for i = 1:(4 + CR)
            deinterleaved(idx_start + i - 1) = bitshift(symbols(idx_start + i - 1), -mod(i-1, SF));
        end
    end
end

function dewhitened = lora_dewhiten(symbols)
% De-whiten（与白化相同，XOR操作自逆）
    dewhitened = lora_whiten(symbols);
end

function decoded = lora_hamming_decode(symbols, CR)
% Hamming解码（简化）
    N_bytes = floor(length(symbols) / 2);
    decoded = zeros(1, N_bytes);
    
    for i = 1:N_bytes
        low_nibble = symbols(2*i - 1);
        high_nibble = symbols(2*i);
        decoded(i) = bitand(low_nibble, 0x0F) + bitshift(bitand(high_nibble, 0x0F), 4);
    end
end

function crc = calculate_crc8(data)
% 计算CRC-8校验（与发射机相同）
    crc = 0;
    poly = 0x07;
    
    for i = 1:length(data)
        crc = bitxor(crc, data(i));
        for j = 1:8
            if bitand(crc, 0x80)
                crc = bitxor(bitshift(crc, 1), poly);
            else
                crc = bitshift(crc, 1);
            end
        end
    end
    crc = bitand(crc, 0xFF);
end
