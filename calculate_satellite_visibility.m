function [visibility, sat_state] = calculate_satellite_visibility(params, node_assignments)
% CALCULATE_SATELLITE_VISIBILITY 计算卫星可见性（优化版）
%
% 优化内容:
%   1. 修正最大天顶角计算
%   2. 简化计算提高效率
%   3. 提高卫星可见率

    %% ==================== 初始化 ====================
    if params.output.verbose
        fprintf('=== 计算卫星可见性 ===\n');
    end
    
    rng(params.sim.random_seed);
    
    %% ==================== 卫星轨道参数 ====================
    N = params.sat.N_satellites;           
    inc = params.sat.inclination * pi/180; 
    P = params.sat.N_planes;               
    F = params.sat.F_phasing;              
    h = params.sat.altitude;               
    Ro = params.sat.R_earth;               
    r = params.sat.r_orbit;                
    
    % 物理常数
    mu = 3.986e14;                         
    omega = sqrt(mu / r^3);                
    T_orbit = 2*pi*sqrt(r^3/mu);           
    
    % 时间参数
    dt = params.sim.dt;                    
    t_sim = params.subscribe.window_duration;  
    t = 0:dt:t_sim;                        
    N_times = length(t);
    
    %% ==================== 计算最大天顶角（修正）====================
    beamwidth = params.sat.beamwidth * pi/180;
    alpha = params.sat.alpha_ratio;
    
    % 方法1: 波束限制的最大天顶角
    varphi_beam = beamwidth / 2;  % 波束边缘对应的天顶角
    
    % 方法2: 地平线限制的最大天顶角
    varphi_horizon = acos(alpha);
    
    % 取两者较小值作为实际最大天顶角
    varphi_max = min(varphi_beam, varphi_horizon);
    
    if params.output.verbose
        fprintf('  波束限制天顶角: %.2f 度\n', varphi_beam * 180/pi);
        fprintf('  地平线限制天顶角: %.2f 度\n', varphi_horizon * 180/pi);
        fprintf('  实际最大天顶角: %.2f 度\n', varphi_max * 180/pi);
    end
    
    %% ==================== 生成Walker星座 ====================
    Nt = length(node_assignments.node_id); 
    rho_sat = r / Ro;
    
    % 初始化轨道存储
    x_sat = zeros(N, N_times);
    y_sat = zeros(N, N_times);
    z_sat = zeros(N, N_times);
    
    % Walker-Delta配置
    sat_idx = 1;
    for plane_idx = 1:P
        RAAN = 2*pi/P * (plane_idx - 1);
        
        sats_per_plane = ceil(N / P);
        for sat_in_plane = 1:sats_per_plane
            if sat_idx > N
                break;
            end
            
            M = 2*pi/sats_per_plane * (sat_in_plane - 1) + 2*pi/N * F * (plane_idx - 1);
            
            % 生成轨道
            for ti = 1:N_times
                % 位置计算（简化）
                angle = omega * t(ti) + M;
                
                % 基础轨道
                x_basic = cos(angle) * rho_sat;
                y_basic = sin(angle) * rho_sat;
                z_basic = 0;
                
                % 应用倾角
                x_orbit = x_basic;
                y_orbit = y_basic * cos(inc);
                z_orbit = y_basic * sin(inc);
                
                % 应用RAAN
                x_sat(sat_idx, ti) = x_orbit * cos(RAAN) - y_orbit * sin(RAAN);
                y_sat(sat_idx, ti) = x_orbit * sin(RAAN) + y_orbit * cos(RAAN);
                z_sat(sat_idx, ti) = z_orbit;
            end
            
            sat_idx = sat_idx + 1;
        end
    end
    
    %% ==================== 计算节点可见性（简化高效版）====================
    % 初始化
    availability = zeros(Nt, N_times);
    serving_satellite = zeros(Nt, N_times);
    slant_dist_avg = zeros(Nt, 1);
    
    for node_idx = 1:Nt
        % 节点位置
        lat = node_assignments.latitude(node_idx) * pi/180;
        lon = node_assignments.longitude(node_idx) * pi/180;
        
        % 节点在ECI坐标系中的位置
        x_node = cos(lat) * cos(lon);
        y_node = cos(lat) * sin(lon);
        z_node = sin(lat);
        
        for ti = 1:N_times
            min_dist = Inf;
            best_sat = 0;
            
            for sat_idx = 1:N
                % 卫星到节点的距离（简化计算）
                dx = x_sat(sat_idx, ti) - x_node;
                dy = y_sat(sat_idx, ti) - y_node;
                dz = z_sat(sat_idx, ti) - z_node;
                
                dist = sqrt(dx*dx + dy*dy + dz*dz);
                
                % 计算天顶角
                cos_varphi = (r*r + Ro*Ro - dist*dist*Ro*Ro) / (2*r*Ro);
                cos_varphi = max(-1, min(1, cos_varphi));  % 限制范围
                varphi = acos(cos_varphi);
                
                % 判断可见性
                if varphi < varphi_max && dist < min_dist
                    min_dist = dist;
                    best_sat = sat_idx;
                end
            end
            
            if best_sat > 0
                availability(node_idx, ti) = 1;
                serving_satellite(node_idx, ti) = best_sat;
                slant_dist_avg(node_idx) = slant_dist_avg(node_idx) + min_dist * Ro;
            end
        end
        
        % 计算平均距离
        visible_count = sum(availability(node_idx, :));
        if visible_count > 0
            slant_dist_avg(node_idx) = slant_dist_avg(node_idx) / visible_count;
        end
        
        if params.output.verbose && mod(node_idx, 100) == 0
            fprintf('  已处理 %d/%d 节点\n', node_idx, Nt);
        end
    end
    
    %% ==================== 计算可见性统计 ====================
    avg_availability = mean(availability, 2);
    overall_availability = mean(avg_availability);
    
    %% ==================== 输出结果 ====================
    visibility = struct();
    visibility.availability = availability;          
    visibility.serving_satellite = serving_satellite; 
    visibility.slant_dist_avg = slant_dist_avg;       
    visibility.avg_availability = avg_availability;   
    visibility.varphi_max = varphi_max;               
    visibility.time_vector = t;                       
    
    sat_state = struct();
    sat_state.x_sat = x_sat;                         
    sat_state.y_sat = y_sat;                         
    sat_state.z_sat = z_sat;                         
    sat_state.orbit_period = T_orbit;                
    sat_state.N_satellites = N;                      
    
    if params.output.verbose
        fprintf('  卫星数: %d\n', N);
        fprintf('  仿真时长: %.1f 秒\n', t_sim);
        fprintf('  时间步长: %.1f 秒\n', dt);
        fprintf('  平均可见率: %.2f%%\n', overall_availability * 100);
        fprintf('  最大天顶角: %.2f 度\n', varphi_max * 180/pi);
    end
end
