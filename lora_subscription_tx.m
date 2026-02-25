function [tx_signal, packet_info] = lora_subscription_tx(node_id, group_id, params)
% LORA_SUBSCRIPTION_TX LoRa订阅消息发射机（简化版）
%
% 输入:
%   node_id - 节点ID
%   group_id - 多播组ID
%   params - 配置参数结构体
%
% 输出:
%   tx_signal - 发射信号（复基带）
%   packet_info - 数据包信息
%
% 功能:
%   生成订阅请求的LoRa调制信号
%
% 关联原项目:
%   - 简化自first_project/LoRa_Tx.m
%   - 专门用于订阅消息场景

    %% ==================== 参数提取 ====================
    SF = params.lora.SF;              % 扩频因子
    BW = params.lora.BW;              % 带宽
    Tx_power = params.lora.Tx_power;  % 发射功率(dBm)
    Fs = params.lora.Fs;              % 采样频率
    CR = params.lora.CR;              % 编码率
    n_preamble = params.lora.n_preamble;  % 前导码符号数
    
    %% ==================== 构造订阅消息 ====================
    % 订阅消息格式 (简化)
    % [类型(1B) | 节点ID(2B) | 组ID(1B) | 时间戳(4B) | CRC(2B)]
    
    msg_type = uint8(1);              % 1 = 订阅请求
    msg_node_id = uint16(node_id);
    msg_group_id = uint8(group_id);
    msg_timestamp = uint32(floor(now * 86400));  % 秒级时间戳
    
    % 构造消息字节
    message_bytes = [msg_type, ...
                     bitand(msg_node_id, 0xFF), bitshift(msg_node_id, -8), ...
                     msg_group_id, ...
                     bitand(msg_timestamp, 0xFF), bitshift(msg_timestamp, -8), ...
                     bitand(bitshift(msg_timestamp, -16), 0xFF), bitand(bitshift(msg_timestamp, -24), 0xFF)];
    
    % 计算CRC (简化)
    crc = calculate_crc8(message_bytes);
    message_bytes = [message_bytes, crc];
    
    % 转换为字符串格式（兼容原LoRa_Tx）
    message_str = char(message_bytes);
    
    %% ==================== LoRa编码 ====================
    % 步骤1: 字节到符号映射
    N_payload = length(message_bytes);
    
    % 步骤2: Hamming编码
    encoded_symbols = lora_hamming_encode(message_bytes, CR);
    
    % 步骤3: 白化（加扰）
    whitened_symbols = lora_whiten(encoded_symbols);
    
    % 步骤4: 交织
    interleaved_symbols = lora_interleave(whitened_symbols, SF, CR);
    
    % 步骤5: Gray映射
    gray_symbols = lora_gray_map(interleaved_symbols);
    
    %% ==================== LoRa调制 ====================
    % 生成前导码
    preamble_signal = generate_preamble(SF, BW, Fs, n_preamble);
    
    % 生成同步字
    sync_signal = generate_sync_word(SF, BW, Fs);
    
    % 调制有效载荷
    payload_signal = lora_modulate(gray_symbols, SF, BW, Fs);
    
    % 组装完整数据包
    baseband_signal = [preamble_signal; sync_signal; payload_signal];
    
    %% ==================== 功率调整 ====================
    % 转换为线性功率
    power_linear = 10^(Tx_power / 10) / 1000;  % Watts
    
    % 归一化后应用功率
    tx_signal = baseband_signal * sqrt(power_linear);
    
    %% ==================== 数据包信息 ====================
    packet_info = struct();
    packet_info.node_id = node_id;
    packet_info.group_id = group_id;
    packet_info.message_bytes = message_bytes;
    packet_info.length_bytes = length(message_bytes);
    packet_info.n_symbols = length(gray_symbols);
    packet_info.duration_sec = length(tx_signal) / Fs;
    packet_info.power_dBm = Tx_power;
    packet_info.SF = SF;
    packet_info.BW = BW;
    
end

%% ==================== 辅助函数 ====================

function crc = calculate_crc8(data)
% 计算CRC-8校验
    crc = 0;
    poly = 0x07;  % CRC-8多项式
    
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

function encoded = lora_hamming_encode(data, CR)
% Hamming编码 (简化版)
    % CR=1: (4,5), CR=2: (4,6), CR=3: (4,7), CR=4: (4,8)
    
    % 简化处理：直接使用数据
    encoded = zeros(1, length(data) * 2);
    for i = 1:length(data)
        encoded(2*i-1) = bitand(data(i), 0x0F);
        encoded(2*i) = bitshift(data(i), -4);
    end
end

function whitened = lora_whiten(symbols)
% 白化加扰
    % 使用简单LFSR生成白化序列
    lfsr_state = 0xFF;
    whitened = zeros(1, length(symbols));
    
    for i = 1:length(symbols)
        % LFSR步进
        new_bit = bitxor(bitget(lfsr_state, 1), bitget(lfsr_state, 2));
        new_bit = bitxor(new_bit, bitget(lfsr_state, 3));
        new_bit = bitxor(new_bit, bitget(lfsr_state, 7));
        lfsr_state = bitshift(lfsr_state, 1) + new_bit;
        
        whitened(i) = bitxor(symbols(i), lfsr_state);
    end
end

function interleaved = lora_interleave(symbols, SF, CR)
% 交织
    M = 2^SF;
    
    % 分块处理
    N_blocks = floor(length(symbols) / (4 + CR));
    interleaved = zeros(1, N_blocks * (4 + CR));
    
    for blk = 1:N_blocks
        idx_start = (blk-1) * (4 + CR) + 1;
        idx_end = blk * (4 + CR);
        block = symbols(idx_start:idx_end);
        
        % 对角线交织
        for i = 1:length(block)
            interleaved(idx_start + i - 1) = bitshift(block(i), mod(i-1, SF));
        end
    end
end

function gray_symbols = lora_gray_map(symbols)
% Gray映射
    for i = 1:length(symbols)
        gray_symbols(i) = bitxor(symbols(i), bitshift(symbols(i), -1));
    end
end

function preamble = generate_preamble(SF, BW, Fs, n_symbols)
% 生成前导码（上啁啾）
    M = 2^SF;
    Ts = M / BW;                    % 符号时长
    Ns = round(Fs * Ts);            % 每符号采样点数
    
    % 单个上啁啾
    t = (0:Ns-1)' / Fs;
    freq = BW / Ts * t - BW/2;      % 频率扫描
    phase = cumtrapz(t, freq);
    chirp = exp(1j * 2 * pi * phase);
    
    % 重复n_symbols次
    preamble = repmat(chirp, n_symbols, 1);
end

function sync = generate_sync_word(SF, BW, Fs)
% 生成同步字
    M = 2^SF;
    Ts = M / BW;
    Ns = round(Fs * Ts);
    
    t = (0:Ns-1)' / Fs;
    
    % 上啁啾
    freq_up = BW / Ts * t - BW/2;
    phase_up = cumtrapz(t, freq_up);
    chirp_up = exp(1j * 2 * pi * phase_up);
    
    % 下啁啾
    freq_down = -BW / Ts * t + BW/2;
    phase_down = cumtrapz(t, freq_down);
    chirp_down = exp(1j * 2 * pi * phase_down);
    
    % 同步字: 2个上啁啾 + 2个下啁啾
    sync = [chirp_up; chirp_up; chirp_down; chirp_down];
end

function signal = lora_modulate(symbols, SF, BW, Fs)
% LoRa调制
    M = 2^SF;
    Ts = M / BW;
    Ns = round(Fs * Ts);
    
    signal = zeros(length(symbols) * Ns, 1);
    
    for i = 1:length(symbols)
        % 符号值决定起始频率
        sym_val = symbols(i);
        
        % 生成啁啾
        t = (0:Ns-1)' / Fs;
        freq_offset = sym_val * BW / M;
        freq = mod(freq_offset + BW/Ts * t, BW) - BW/2;
        phase = cumtrapz(t, freq);
        chirp = exp(1j * 2 * pi * phase);
        
        % 添加到输出信号
        idx_start = (i-1) * Ns + 1;
        idx_end = i * Ns;
        signal(idx_start:idx_end) = chirp;
    end
end
