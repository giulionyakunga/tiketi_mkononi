class ServerMetrics {
  final String timestamp;
  final int requestCount;
  final int dailyActiveUsers;
  final int monthyTotalTransactions;
  final int lastMonthyTotalTransactions;
  final String avgRequestDurationMs;
  final int errorCount;
  final RAMUsage ramUsage;
  final StorageUsage storageUsage;
  final MemoryUsage memoryUsageMB;
  final CpuLoad cpuLoadAvg;
  final String uptimeSeconds;
  bool dnsResolution;
  final int smsBalance;
  final String smsBalance2;

  ServerMetrics({
    required this.timestamp,
    required this.requestCount,
    required this.dailyActiveUsers,
    required this.monthyTotalTransactions,
    required this.lastMonthyTotalTransactions,
    required this.avgRequestDurationMs,
    required this.errorCount,
    required this.ramUsage,
    required this.storageUsage,
    required this.memoryUsageMB,
    required this.cpuLoadAvg,
    required this.uptimeSeconds,
    required this.dnsResolution,
    required this.smsBalance,
    required this.smsBalance2,
  });

  factory ServerMetrics.fromJson(Map<String, dynamic> json) {
    return ServerMetrics(
      timestamp: json['timestamp'],
      requestCount: json['requestCount'] ?? 0,
      dailyActiveUsers: json['daily_active_users'] ?? 0,
      monthyTotalTransactions: json['monthy_total_transactions'] ?? 0,
      lastMonthyTotalTransactions: json['last_monthy_total_transactions'] ?? 0,
      avgRequestDurationMs: json['avgRequestDurationMs'],
      errorCount: json['errorCount'] ?? 0,
      ramUsage: RAMUsage.fromJson(json['ram']),
      storageUsage: StorageUsage.fromJson(json['storage']),
      memoryUsageMB: MemoryUsage.fromJson(json['memoryUsageMB']),
      cpuLoadAvg: CpuLoad.fromJson(json['cpuLoadAvg']),
      uptimeSeconds: json['uptimeSeconds'],
      dnsResolution: json['dns_resolution'] ?? true,
      smsBalance: json['sms_balance'] ?? 0,
      smsBalance2: json['sms_balance_2'].toString(),
    );
  }
}

class RAMUsage {
  final double totalMB;
  final double totalGB;
  final double usedMB;
  final double usedGB;
  final double freeMB;
  final double freeGB;
  final double usedPercent;
  final double freePercent;

  RAMUsage({
    required this.totalMB,
    required this.totalGB,
    required this.usedMB,
    required this.usedGB,
    required this.freeMB,
    required this.freeGB,
    required this.usedPercent,
    required this.freePercent,
  });

  factory RAMUsage.fromJson(Map<String, dynamic> json) {
    return RAMUsage(
      totalMB: json['totalMB']?.toDouble() ?? 0.0,
      totalGB: json['totalGB']?.toDouble() ?? 0.0,
      usedMB: json['usedMB']?.toDouble() ?? 0.0,
      usedGB: json['usedGB']?.toDouble() ?? 0.0,
      freeMB: json['freeMB']?.toDouble() ?? 0.0,
      freeGB: json['freeGB']?.toDouble() ?? 0.0,
      usedPercent: json['usedPercent']?.toDouble() ?? 0.0,
      freePercent: json['freePercent']?.toDouble() ?? 0.0,
    );
  }
}

class StorageUsage {
  final String path;
  final double totalGB;
  final double usedGB;
  final double freeGB;
  final double availableGB;
  final double usedPercent;
  final double freePercent;

  StorageUsage({
    required this.path,
    required this.totalGB,
    required this.usedGB,
    required this.freeGB,
    required this.availableGB,
    required this.usedPercent,
    required this.freePercent,
  });

  factory StorageUsage.fromJson(Map<String, dynamic> json) {
    return StorageUsage(
      path: json['path'].toString(),
      totalGB: json['totalGB']?.toDouble() ?? 0.0,
      usedGB: json['usedGB']?.toDouble() ?? 0.0,
      freeGB: json['freeGB']?.toDouble() ?? 0.0,
      availableGB: json['availableGB']?.toDouble() ?? 0.0,
      usedPercent: json['usedPercent']?.toDouble() ?? 0.0,
      freePercent: json['freePercent']?.toDouble() ?? 0.0,
    );
  }
}

class MemoryUsage {
  final String rss;
  final String heapUsed;
  final String heapTotal;

  MemoryUsage({
    required this.rss,
    required this.heapUsed,
    required this.heapTotal,
  });

  factory MemoryUsage.fromJson(Map<String, dynamic> json) {
    return MemoryUsage(
      rss: json['rss'].toString(),
      heapUsed: json['heapUsed'].toString(),
      heapTotal: json['heapTotal'].toString(),
    );
  }
}

class CpuLoad {
  final double m1;
  final double m5;
  final double m15;

  CpuLoad({
    required this.m1,
    required this.m5,
    required this.m15,
  });

  factory CpuLoad.fromJson(Map<String, dynamic> json) {
  return CpuLoad(
    m1: json['1m']?.toDouble() ?? 0.0,
    m5: json['5m']?.toDouble() ?? 0.0,
    m15: json['15m']?.toDouble() ?? 0.0,
  );
}
}