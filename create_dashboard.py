import json
import urllib.request
import base64
import sys

dashboard = {
    "id": 3490702373658624,
    "uid": "healthassistant-overview",
    "title": "HealthAssistant - Production Live Overview",
    "tags": ["production", "healthassistant", "sre", "overview"],
    "timezone": "browser",
    "schemaVersion": 42,
    "version": 3,
    "refresh": "5s",
    "time": {
        "from": "now-1h",
        "to": "now"
    },
    "timepicker": {
        "refresh_intervals": ["5s", "10s", "30s", "1m", "5m", "15m", "30m", "1h", "2h", "1d"]
    },
    "panels": [
        # --- Top Row: 3-Second Executive KPI Stat Cards (y=0, h=4) ---
        {
            "id": 1,
            "title": "서비스 가용 상태 (Backend Health)",
            "type": "stat",
            "gridPos": {"h": 4, "w": 4, "x": 0, "y": 0},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "up{job=\"healthassistant-backend\"}",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {"text": "DOWN (장애)", "color": "red"},
                                "1": {"text": "OPERATIONAL", "color": "green"}
                            }
                        }
                    ],
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "red"},
                            {"value": 1, "color": "green"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "colorMode": "background",
                "graphMode": "none",
                "textMode": "auto"
            }
        },
        {
            "id": 2,
            "title": "인입 HTTP 총 요청 수 (최근 5분)",
            "type": "stat",
            "gridPos": {"h": 4, "w": 4, "x": 4, "y": 0},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum(increase(http_server_requests_seconds_count{application=\"healthassistant-backend\"}[5m]))",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "req",
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "blue"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "colorMode": "value",
                "graphMode": "area",
                "textMode": "auto"
            }
        },
        {
            "id": 3,
            "title": "HTTP 5xx 서버 에러 (최근 5분)",
            "type": "stat",
            "gridPos": {"h": 4, "w": 4, "x": 8, "y": 0},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum(increase(http_server_requests_seconds_count{application=\"healthassistant-backend\", status=~\"5..\"}[5m])) or vector(0)",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "short",
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "green"},
                            {"value": 1, "color": "red"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "colorMode": "value",
                "graphMode": "area",
                "textMode": "auto"
            }
        },
        {
            "id": 4,
            "title": "HikariCP 활성 커넥션 (Active)",
            "type": "gauge",
            "gridPos": {"h": 4, "w": 4, "x": 12, "y": 0},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "hikaricp_connections_active{application=\"healthassistant-backend\"}",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "min": 0,
                    "max": 30,
                    "unit": "short",
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "green"},
                            {"value": 15, "color": "yellow"},
                            {"value": 25, "color": "red"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "showThresholdLabels": False,
                "showThresholdMarkers": True
            }
        },
        {
            "id": 5,
            "title": "HikariCP 대기 스레드 (Pending)",
            "type": "stat",
            "gridPos": {"h": 4, "w": 4, "x": 16, "y": 0},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum(hikaricp_connections_pending{application=\"healthassistant-backend\"})",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "mappings": [
                        {
                            "type": "value",
                            "options": {
                                "0": {"text": "0 (정상)", "color": "green"}
                            }
                        }
                    ],
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "green"},
                            {"value": 1, "color": "red"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "colorMode": "value",
                "graphMode": "none",
                "textMode": "auto"
            }
        },
        {
            "id": 6,
            "title": "DLQ 오류 격리 (Dead Letter Queue)",
            "type": "stat",
            "gridPos": {"h": 4, "w": 4, "x": 20, "y": 0},
            "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
            "targets": [
                {
                    "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
                    "dimensions": {"QueueName": "healthassistant-analysis-dlq"},
                    "expression": "",
                    "id": "",
                    "label": "격리 메시지 수",
                    "logGroups": [],
                    "matchExact": False,
                    "metricEditorMode": 0,
                    "metricName": "ApproximateNumberOfMessagesVisible",
                    "metricQueryType": 0,
                    "namespace": "AWS/SQS",
                    "period": "",
                    "queryLanguage": "CWLI",
                    "queryMode": "Metrics",
                    "refId": "A",
                    "region": "default",
                    "sqlExpression": "",
                    "statistic": "Maximum"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "green"},
                            {"value": 1, "color": "red"}
                        ]
                    }
                }
            },
            "options": {
                "reduceOptions": {"values": False, "calcs": ["lastNotNull"]},
                "colorMode": "background",
                "graphMode": "none",
                "textMode": "auto"
            }
        },

        # --- ROW 1: 백엔드 애플리케이션 & HikariCP 커넥션 풀 상세 (y=4) ---
        {
            "id": 100,
            "title": "☕ 백엔드 애플리케이션 트래픽 & HikariCP 커넥션 풀 상세",
            "type": "row",
            "gridPos": {"h": 1, "w": 24, "x": 0, "y": 4},
            "collapsed": False
        },
        {
            "id": 7,
            "title": "HTTP 요청 추이 (상태 코드별: 2xx / 4xx / 5xx)",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 8, "x": 0, "y": 5},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum by (status) (rate(http_server_requests_seconds_count{application=\"healthassistant-backend\"}[1m]))",
                    "legendFormat": "HTTP {{status}} (req/s)",
                    "refId": "A"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2,
                        "spanNulls": False
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },
        {
            "id": 8,
            "title": "HikariCP 커넥션 풀 상태 (Active / Idle / Pending)",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 8, "x": 8, "y": 5},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "hikaricp_connections_active{application=\"healthassistant-backend\"}",
                    "legendFormat": "Active (사용 중)",
                    "refId": "A"
                },
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "hikaricp_connections_idle{application=\"healthassistant-backend\"}",
                    "legendFormat": "Idle (유휴)",
                    "refId": "B"
                },
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "hikaricp_connections_pending{application=\"healthassistant-backend\"}",
                    "legendFormat": "Pending (대기/병목)",
                    "refId": "C"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2,
                        "spanNulls": False
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },
        {
            "id": 9,
            "title": "JVM Heap 메모리 점유 현황",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 8, "x": 16, "y": 5},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum(jvm_memory_used_bytes{area=\"heap\", application=\"healthassistant-backend\"})",
                    "legendFormat": "Used Heap (현재 사용량)",
                    "refId": "A"
                },
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "sum(jvm_memory_max_bytes{area=\"heap\", application=\"healthassistant-backend\"})",
                    "legendFormat": "Max Heap (최대 한도)",
                    "refId": "B"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "bytes",
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2,
                        "spanNulls": False
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },

        # --- ROW 2: 비동기 메시지 파이프라인 & DLQ 에러 격리 (SQS) (y=13) ---
        {
            "id": 200,
            "title": "⚡ 비동기 메시지 파이프라인 & DLQ 에러 격리 (SQS)",
            "type": "row",
            "gridPos": {"h": 1, "w": 24, "x": 0, "y": 13},
            "collapsed": False
        },
        {
            "id": 10,
            "title": "SQS 대기열 메시지 vs DLQ 격리 메시지",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 12, "x": 0, "y": 14},
            "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
            "targets": [
                {
                    "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
                    "dimensions": {"QueueName": "healthassistant-analysis-requests"},
                    "expression": "",
                    "id": "",
                    "label": "분석 요청 대기열 (requests)",
                    "logGroups": [],
                    "matchExact": False,
                    "metricEditorMode": 0,
                    "metricName": "ApproximateNumberOfMessagesVisible",
                    "metricQueryType": 0,
                    "namespace": "AWS/SQS",
                    "period": "",
                    "queryLanguage": "CWLI",
                    "queryMode": "Metrics",
                    "refId": "A",
                    "region": "default",
                    "sqlExpression": "",
                    "statistic": "Maximum"
                },
                {
                    "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
                    "dimensions": {"QueueName": "healthassistant-analysis-dlq"},
                    "expression": "",
                    "id": "",
                    "label": "실패 격리 큐 (DLQ)",
                    "logGroups": [],
                    "matchExact": False,
                    "metricEditorMode": 0,
                    "metricName": "ApproximateNumberOfMessagesVisible",
                    "metricQueryType": 0,
                    "namespace": "AWS/SQS",
                    "period": "",
                    "queryLanguage": "CWLI",
                    "queryMode": "Metrics",
                    "refId": "B",
                    "region": "default",
                    "sqlExpression": "",
                    "statistic": "Maximum"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },
        {
            "id": 11,
            "title": "AI 분석 워커(Worker) ECS Task CPU 사용률",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 12, "x": 12, "y": 14},
            "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
            "targets": [
                {
                    "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
                    "dimensions": {
                        "ClusterName": "healthassistant-cluster",
                        "ServiceName": "healthassistant-analysis-worker-service"
                    },
                    "expression": "",
                    "id": "",
                    "label": "Worker ECS Task CPU (%)",
                    "logGroups": [],
                    "matchExact": False,
                    "metricEditorMode": 0,
                    "metricName": "CPUUtilization",
                    "metricQueryType": 0,
                    "namespace": "AWS/ECS",
                    "period": "",
                    "queryLanguage": "CWLI",
                    "queryMode": "Metrics",
                    "refId": "A",
                    "region": "default",
                    "sqlExpression": "",
                    "statistic": "Average"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "percent",
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },

        # --- ROW 3: 데이터베이스 및 호스트 인프라 (RDS & EC2 Monitoring) (y=22) ---
        {
            "id": 300,
            "title": "🐘 데이터베이스 및 호스트 인프라 (RDS & EC2 Monitoring)",
            "type": "row",
            "gridPos": {"h": 1, "w": 24, "x": 0, "y": 22},
            "collapsed": False
        },
        {
            "id": 12,
            "title": "RDS PostgreSQL CPU 사용률 (goormdb-private)",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 12, "x": 0, "y": 23},
            "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
            "targets": [
                {
                    "datasource": {"type": "cloudwatch", "uid": "eg1no1akicw74b"},
                    "dimensions": {"DBInstanceIdentifier": "goormdb-private"},
                    "expression": "",
                    "id": "",
                    "label": "RDS CPU Utilization",
                    "logGroups": [],
                    "matchExact": False,
                    "metricEditorMode": 0,
                    "metricName": "CPUUtilization",
                    "metricQueryType": 0,
                    "namespace": "AWS/RDS",
                    "period": "",
                    "queryLanguage": "CWLI",
                    "queryMode": "Metrics",
                    "refId": "A",
                    "region": "default",
                    "sqlExpression": "",
                    "statistic": "Average"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "percent",
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2
                    },
                    "thresholds": {
                        "mode": "absolute",
                        "steps": [
                            {"value": 0, "color": "green"},
                            {"value": 75, "color": "yellow"},
                            {"value": 85, "color": "red"}
                        ]
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        },
        {
            "id": 13,
            "title": "모니터링 EC2 호스트 CPU 및 RAM 사용 현황",
            "type": "timeseries",
            "gridPos": {"h": 8, "w": 12, "x": 12, "y": 23},
            "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
            "targets": [
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "100 - (avg by (instance) (rate(node_cpu_seconds_total{mode=\"idle\", job=\"monitoring-node\"}[5m])) * 100)",
                    "legendFormat": "EC2 Host CPU Usage (%)",
                    "refId": "A"
                },
                {
                    "datasource": {"type": "prometheus", "uid": "ag1dob1hlsb28e"},
                    "expr": "(1 - (node_memory_MemAvailable_bytes{job=\"monitoring-node\"} / node_memory_MemTotal_bytes{job=\"monitoring-node\"})) * 100",
                    "legendFormat": "EC2 Host RAM Usage (%)",
                    "refId": "B"
                }
            ],
            "fieldConfig": {
                "defaults": {
                    "unit": "percent",
                    "color": {"mode": "palette-classic"},
                    "custom": {
                        "fillOpacity": 0,
                        "lineWidth": 2
                    }
                }
            },
            "options": {
                "legend": {"displayMode": "list", "placement": "bottom"}
            }
        }
    ]
}

payload = {
    "dashboard": dashboard,
    "overwrite": True,
    "folderId": 0
}

data = json.dumps(payload).encode('utf-8')
_gf_user = __import__('os').environ.get("GRAFANA_USER", "admin")
_gf_pass = __import__('os').environ.get("GRAFANA_PASS", "")
req = urllib.request.Request("http://localhost:3000/api/dashboards/db", data=data, headers={
    "Content-Type": "application/json",
    "Authorization": "Basic " + base64.b64encode(f"{_gf_user}:{_gf_pass}".encode('utf-8')).decode('ascii')
})

try:
    with urllib.request.urlopen(req) as resp:
        result = json.loads(resp.read().decode('utf-8'))
        print("DASHBOARD_UPDATED_SUCCESS:")
        print(json.dumps(result, indent=2))
except Exception as e:
    print("DASHBOARD_UPDATE_ERROR:", e)
    if hasattr(e, 'read'):
        print(e.read().decode('utf-8'))
    sys.exit(1)
