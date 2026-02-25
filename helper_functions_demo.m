function helper_functions_demo()
% HELPER_FUNCTIONS_DEMO 辅助函数演示与测试
%
% 功能:
%   1. 提供各辅助函数的说明
%   2. 可用于测试各函数功能
%   3. 包含常用的数学和统计工具函数

    fprintf('============================================================\n');
    fprintf('           辅助函数模块 - 使用说明\n');
    fprintf('============================================================\n\n');
    
    fprintf('本模块包含以下辅助函数:\n\n');
    fprintf('1. zipfrnd_custom(alpha, n, m) - Zipf分布随机数生成\n');
    fprintf('2. uniformrnd_custom(n, m) - 均匀分布随机数生成\n');
    fprintf('3. calculate_orbit_period(h) - 计算轨道周期\n');
    fprintf('4. calculate_slant_distance(h, elevation) - 计算滑动距离\n');
    fprintf('5. calculate_free_space_loss(distance, freq) - 自由空间损耗\n');
    fprintf('6. calculate_loRa_airtime(SF, BW, payload_len) - LoRa空中时长\n');
    fprintf('7. calculate_energy_consumption(power_dBm, duration) - 能耗计算\n');
    fprintf('8. calculate_collision_probability(N_tx, T_packet, T_window) - 碰撞概率\n\n');
    
end

%% ==================== 分布生成函数 ====================

function X = zipfrnd_custom(alpha, n, m)
% ZIPFRND_CUSTOM 生成Zipf分布随机数
%
% 输入:
%   alpha - Zipf分布参数 (通常1.0-1.5)
%   n - 内容总数
%   m - 生成随机数个数
%
% 输出:
%   X - 随机数向量 (值范围1到n)
%
% 公式: P(x) = x^(-alpha) / sum(x^(-alpha))

    % 计算每个值的概率
    Prob = zeros(1, n);
    for idx = 1:n
        Prob(idx) = (1/idx)^alpha;
    end
    Prob = Prob / sum(Prob);
    
    % 计算累积分布函数(CDF)
    CDF = cumsum(Prob);
    
    % 使用逆变换法生成随机数
    X = zeros(1, m);
    for idx2 = 1:m
        u = rand();
        % 找到第一个CDF大于u的索引
        X(idx2) = find(CDF >= u, 1, 'first');
    end
end

function X = uniformrnd_custom(n, m)
% UNIFORMRND_CUSTOM 生成均匀分布随机整数
%
% 输入:
%   n - 最大值
%   m - 生成个数
%
% 输出:
%   X - 随机数向量 (值范围1到n)

    X = randi([1, n], 1, m);
end

%% ==================== 轨道计算函数 ====================

function T = calculate_orbit_period(h)
% CALCULATE_ORBIT_PERIOD 计算卫星轨道周期
%
% 输入:
%   h - 轨道高度 (m)
%
% 输出:
%   T - 轨道周期 (s)
%
% 公式: T = 2*pi*sqrt((R_earth + h)^3 / mu)

    R_earth = 6371e3;      % 地球半径 (m)
    mu = 3.986e14;         % 地球引力常数 (m^3/s^2)
    
    r = R_earth + h;
    T = 2 * pi * sqrt(r^3 / mu);
end

function d = calculate_slant_distance(h, elevation_deg)
% CALCULATE_SLANT_DISTANCE 计算卫星到地面站的滑动距离
%
% 输入:
%   h - 卫星高度 (m)
%   elevation_deg - 仰角 (度)
%
% 输出:
%   d - 滑动距离 (m)

    R_earth = 6371e3;
    r = R_earth + h;
    
    elevation = elevation_deg * pi / 180;
    
    % 公式: d = R_earth * (sqrt((r/R_earth)^2 - cos^2(elevation)) - sin(elevation))
    ratio = r / R_earth;
    d = R_earth * (sqrt(ratio^2 - cos(elevation)^2) - sin(elevation));
end

%% ==================== 无线电传播函数 ====================

function FSPL = calculate_free_space_loss(distance, freq)
% CALCULATE_FREE_SPACE_LOSS 计算自由空间路径损耗
%
% 输入:
%   distance - 距离 (m)
%   freq - 频率 (Hz)
%
% 输出:
%   FSPL - 自由空间路径损耗 (dB)
%
% 公式: FSPL = 20*log10(4*pi*d*f/c)

    c = 3e8;  % 光速 (m/s)
    FSPL = 20*log10(distance) + 20*log10(freq) + 20*log10(4*pi/c);
end

function excess_loss = calculate_excess_path_loss(elevation_deg, env_params)
% CALCULATE_EXCESS_PATH_LOSS 计算附加路径损耗(阴影衰落)
%
% 输入:
%   elevation_deg - 仰角 (度)
%   env_params - 环境参数 [beta, LoS_mean, LoS_std, NLoS_mean, NLoS_std]
%
% 输出:
%   excess_loss - 附加损耗 (dB)

    beta = env_params(1);
    LoS_mean = env_params(2);
    LoS_std = env_params(3);
    NLoS_mean = env_params(4);
    NLoS_std = env_params(5);
    
    % LoS概率
    P_LoS = exp(-beta / tand(elevation_deg));
    
    % 随机选择LoS或NLoS
    if rand() < P_LoS
        excess_loss = LoS_mean + LoS_std * randn();
    else
        excess_loss = NLoS_mean + NLoS_std * randn();
    end
end

%% ==================== LoRa相关函数 ====================

function airtime = calculate_lora_airtime(SF, BW, payload_len)
% CALCULATE_LORA_AIRTIME 计算LoRa数据包空中时长
%
% 输入:
%   SF - 扩频因子 (7-12)
%   BW - 带宽 (Hz)
%   payload_len - 有效载荷长度 (bytes)
%
% 输出:
%   airtime - 空中时长 (s)

    M = 2^SF;              % 符号数
    Ts = M / BW;           % 符号时长
    
    % 前导码: 8个符号
    preamble_symbols = 8;
    
    % 有效载荷符号数 (简化计算)
    % 假设编码率CR=1, 每字节约2个符号
    payload_symbols = payload_len * 2 + 4;  % 加上header
    
    total_symbols = preamble_symbols + payload_symbols;
    airtime = total_symbols * Ts;
end

function symbol_time = calculate_symbol_time(SF, BW)
% CALCULATE_SYMBOL_TIME 计算LoRa符号时长
%
% 输入:
%   SF - 扩频因子
%   BW - 带宽 (Hz)
%
% 输出:
%   symbol_time - 符号时长 (s)

    M = 2^SF;
    symbol_time = M / BW;
end

%% ==================== 能耗计算函数 ====================

function energy_J = calculate_energy_consumption(power_dBm, duration_s)
% CALCULATE_ENERGY_CONSUMPTION 计算能耗
%
% 输入:
%   power_dBm - 发射功率 (dBm)
%   duration_s - 持续时间 (s)
%
% 输出:
%   energy_J - 能量 (Joules)

    power_W = 10^(power_dBm / 10) / 1000;  % dBm转W
    energy_J = power_W * duration_s;
end

function avg_power_mW = calculate_average_power(energy_J, period_s)
% CALCULATE_AVERAGE_POWER 计算平均功率
%
% 输入:
%   energy_J - 能量 (J)
%   period_s - 周期 (s)
%
% 输出:
%   avg_power_mW - 平均功率 (mW)

    avg_power_mW = (energy_J / period_s) * 1000;
end

%% ==================== 随机接入分析函数 ====================

function P_collision = calculate_collision_probability(N_tx, T_packet, T_window)
% CALCULATE_COLLISION_PROBABILITY 计算ALOHA碰撞概率
%
% 输入:
%   N_tx - 同时发送的节点数
%   T_packet - 数据包时长 (s)
%   T_window - 时间窗口 (s)
%
% 输出:
%   P_collision - 碰撞概率
%
% 公式: P_collision = 1 - exp(-2 * G), G = N * T_packet / T_window

    G = N_tx * T_packet / T_window;  % 业务量
    P_collision = 1 - exp(-2 * G);   % 纯ALOHA
end

function P_success = calculate_success_probability(N_tx, T_packet, T_window)
% CALCULATE_SUCCESS_PROBABILITY 计算成功概率
%
% 输入:
%   N_tx - 同时发送的节点数
%   T_packet - 数据包时长 (s)
%   T_window - 时间窗口 (s)
%
% 输出:
%   P_success - 成功概率

    P_collision = calculate_collision_probability(N_tx, T_packet, T_window);
    P_success = 1 - P_collision;
end

function throughput = calculate_throughput(N_tx, T_packet, T_window)
% CALCULATE_THROUGHPUT 计算吞吐量
%
% 输入:
%   N_tx - 同时发送的节点数
%   T_packet - 数据包时长 (s)
%   T_window - 时间窗口 (s)
%
% 输出:
%   throughput - 归一化吞吐量

    G = N_tx * T_packet / T_window;
    throughput = G * exp(-2 * G);  % 纯ALOHA吞吐量
end

%% ==================== 卫星几何计算函数 ====================

function varphi_max = calculate_max_zenith_angle(h, beamwidth_deg)
% CALCULATE_MAX_ZENITH_ANGLE 计算最大天顶角
%
% 输入:
%   h - 卫星高度 (m)
%   beamwidth_deg - 卫星天线波束宽度 (度)
%
% 输出:
%   varphi_max - 最大天顶角 (rad)

    R_earth = 6371e3;
    r = R_earth + h;
    alpha = R_earth / r;
    
    beamwidth = beamwidth_deg * pi / 180;
    
    % 最大天顶角受两种因素限制
    varphi_horizon = acos(alpha);  % 地平线限制
    varphi_beam = asin(sin(beamwidth/2) / alpha) - beamwidth/2;  % 波束限制
    
    varphi_max = min(varphi_horizon, varphi_beam);
end

function footprint_radius = calculate_footprint_radius(h, varphi_max)
% CALCULATE_FOOTPRINT_RADIUS 计算卫星足迹半径
%
% 输入:
%   h - 卫星高度 (m)
%   varphi_max - 最大天顶角 (rad)
%
% 输出:
%   footprint_radius - 足迹半径 (m)

    R_earth = 6371e3;
    footprint_radius = R_earth * varphi_max;
end

function availability = calculate_satellite_availability(N_satellites, h, beamwidth_deg, latitude_deg)
% CALCULATE_SATELLITE_AVAILABILITY 计算卫星可用性
%
% 输入:
%   N_satellites - 卫星数量
%   h - 轨道高度 (m)
%   beamwidth_deg - 波束宽度 (度)
%   latitude_deg - 观测点纬度 (度)
%
% 输出:
%   availability - 可用时间比例

    % 简化模型: 基于轨道周期和覆盖面积
    T_orbit = calculate_orbit_period(h);
    varphi_max = calculate_max_zenith_angle(h, beamwidth_deg);
    footprint_radius = calculate_footprint_radius(h, varphi_max);
    
    R_earth = 6371e3;
    
    % 覆盖面积比例
    coverage_ratio = (1 - cos(varphi_max)) / 2;
    
    % 考虑纬度因素 (极地覆盖更多)
    lat_factor = cos(latitude_deg * pi / 180);
    
    % 简化估计
    availability = min(1, N_satellites * coverage_ratio / (pi * lat_factor + 0.1));
end

%% ==================== 统计分析函数 ====================

function [mean_val, std_val, ci] = calculate_statistics(data, confidence)
% CALCULATE_STATISTICS 计算统计量和置信区间
%
% 输入:
%   data - 数据向量
%   confidence - 置信水平 (如0.95)
%
% 输出:
%   mean_val - 均值
%   std_val - 标准差
%   ci - 置信区间 [lower, upper]

    mean_val = mean(data);
    std_val = std(data);
    n = length(data);
    
    % t分布分位数
    if n > 1
        t_value = tinv((1 + confidence) / 2, n - 1);
        margin = t_value * std_val / sqrt(n);
        ci = [mean_val - margin, mean_val + margin];
    else
        ci = [mean_val, mean_val];
    end
end
