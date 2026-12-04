PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

BEGIN;

CREATE TABLE schema_metadata (
    schema_version TEXT NOT NULL,
    created_at TEXT NOT NULL,
    repository TEXT NOT NULL,
    baseline_head TEXT NOT NULL CHECK (length(baseline_head) = 40)
);

CREATE TABLE phases (
    phase_id TEXT PRIMARY KEY,
    ordinal INTEGER NOT NULL UNIQUE CHECK (ordinal >= 0),
    name TEXT NOT NULL UNIQUE,
    goal TEXT NOT NULL,
    entry_gate TEXT NOT NULL,
    exit_gate TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'planned'
        CHECK (state IN ('planned', 'active', 'blocked', 'complete', 'abandoned'))
);

CREATE TABLE findings (
    finding_id TEXT PRIMARY KEY,
    source TEXT NOT NULL,
    source_reference TEXT NOT NULL,
    title TEXT NOT NULL,
    detail TEXT NOT NULL,
    severity TEXT NOT NULL CHECK (severity IN ('critical', 'high', 'medium', 'low', 'info')),
    state TEXT NOT NULL DEFAULT 'open'
        CHECK (state IN ('open', 'mitigated', 'closed', 'accepted-risk', 'not-reproducible')),
    evidence_note TEXT,
    created_at TEXT NOT NULL,
    closed_at TEXT,
    CHECK ((state = 'closed') = (closed_at IS NOT NULL))
);

CREATE TABLE requirements (
    requirement_id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    statement TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN (
        'security', 'testing', 'performance', 'architecture', 'community',
        'release', 'documentation', 'adoption', 'governance', 'evidence'
    )),
    priority TEXT NOT NULL CHECK (priority IN ('P0', 'P1', 'P2', 'P3')),
    acceptance_criteria TEXT NOT NULL,
    applicability TEXT NOT NULL DEFAULT 'applicable'
        CHECK (applicability IN ('applicable', 'not-applicable', 'conditional')),
    applicability_reason TEXT,
    CHECK (applicability <> 'not-applicable' OR applicability_reason IS NOT NULL)
);

CREATE TABLE finding_requirements (
    finding_id TEXT NOT NULL REFERENCES findings(finding_id) ON DELETE CASCADE,
    requirement_id TEXT NOT NULL REFERENCES requirements(requirement_id) ON DELETE CASCADE,
    PRIMARY KEY (finding_id, requirement_id)
);

CREATE TABLE tasks (
    task_id TEXT PRIMARY KEY,
    phase_id TEXT NOT NULL REFERENCES phases(phase_id),
    title TEXT NOT NULL,
    objective TEXT NOT NULL,
    owner_role TEXT NOT NULL,
    estimated_days REAL NOT NULL CHECK (estimated_days > 0),
    file_scope TEXT NOT NULL,
    test_first_requirement TEXT NOT NULL,
    implementation_notes TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'queued'
        CHECK (state IN ('queued', 'in-progress', 'ready-for-testing', 'in-testing',
                         'reopened', 'operator-blocked', 'complete', 'waived')),
    wave INTEGER NOT NULL DEFAULT 1 CHECK (wave >= 1),
    waiver_id TEXT,
    CHECK ((state = 'waived') = (waiver_id IS NOT NULL))
);

CREATE TABLE task_dependencies (
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    depends_on_task_id TEXT NOT NULL REFERENCES tasks(task_id),
    dependency_type TEXT NOT NULL DEFAULT 'finish-to-start'
        CHECK (dependency_type IN ('finish-to-start', 'evidence', 'interface', 'operator-decision')),
    PRIMARY KEY (task_id, depends_on_task_id, dependency_type),
    CHECK (task_id <> depends_on_task_id)
);

CREATE TABLE requirement_tasks (
    requirement_id TEXT NOT NULL REFERENCES requirements(requirement_id) ON DELETE CASCADE,
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    PRIMARY KEY (requirement_id, task_id)
);

CREATE TABLE controls (
    control_id TEXT PRIMARY KEY,
    framework TEXT NOT NULL,
    framework_version TEXT NOT NULL,
    control_reference TEXT NOT NULL,
    title TEXT NOT NULL,
    applicability TEXT NOT NULL DEFAULT 'applicable'
        CHECK (applicability IN ('applicable', 'not-applicable', 'conditional')),
    applicability_reason TEXT,
    target TEXT NOT NULL,
    current_state TEXT NOT NULL DEFAULT 'unmeasured'
        CHECK (current_state IN ('pass', 'fail', 'partial', 'unmeasured', 'not-applicable')),
    UNIQUE (framework, framework_version, control_reference),
    CHECK (applicability <> 'not-applicable' OR applicability_reason IS NOT NULL)
);

CREATE TABLE control_tasks (
    control_id TEXT NOT NULL REFERENCES controls(control_id) ON DELETE CASCADE,
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    PRIMARY KEY (control_id, task_id)
);

CREATE TABLE test_cases (
    test_id TEXT PRIMARY KEY,
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    test_class TEXT NOT NULL CHECK (test_class IN (
        'unit', 'integration', 'e2e', 'installer', 'upgrade', 'rollback',
        'security', 'performance', 'chaos', 'stress', 'ui', 'mutation',
        'property', 'fresh-clone', 'review', 'documentation'
    )),
    command TEXT NOT NULL,
    expected_result TEXT NOT NULL,
    positive_control TEXT NOT NULL,
    negative_control TEXT NOT NULL,
    repeat_count INTEGER NOT NULL DEFAULT 3 CHECK (repeat_count >= 1),
    live_required INTEGER NOT NULL DEFAULT 1 CHECK (live_required IN (0, 1)),
    UNIQUE (task_id, name)
);

CREATE TABLE evidence (
    evidence_id TEXT PRIMARY KEY,
    task_id TEXT REFERENCES tasks(task_id) ON DELETE CASCADE,
    test_id TEXT REFERENCES test_cases(test_id) ON DELETE CASCADE,
    produced_at TEXT NOT NULL,
    producer TEXT NOT NULL,
    verifier TEXT NOT NULL,
    independence_tier TEXT NOT NULL CHECK (independence_tier IN ('instance', 'model', 'capability', 'human')),
    source_commit TEXT NOT NULL CHECK (length(source_commit) = 40),
    artifact_digest TEXT,
    target_identity TEXT NOT NULL,
    tool_name TEXT NOT NULL,
    tool_version TEXT NOT NULL,
    tool_configuration TEXT NOT NULL,
    command TEXT NOT NULL,
    outcome TEXT NOT NULL CHECK (outcome IN (
        'PASS', 'FAIL', 'SKIP', 'UNCONFIRMED', 'BLIND', 'INCONCLUSIVE', 'NOT_APPLICABLE'
    )),
    report_path TEXT NOT NULL,
    report_sha256 TEXT NOT NULL CHECK (length(report_sha256) = 64),
    positive_control_result TEXT NOT NULL,
    negative_control_result TEXT NOT NULL,
    determinism_runs INTEGER NOT NULL CHECK (determinism_runs >= 1),
    limitations TEXT NOT NULL,
    CHECK (outcome <> 'PASS' OR producer <> verifier),
    CHECK (outcome <> 'PASS' OR artifact_digest IS NOT NULL)
);

CREATE TABLE task_evidence (
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    evidence_id TEXT NOT NULL REFERENCES evidence(evidence_id) ON DELETE CASCADE,
    PRIMARY KEY (task_id, evidence_id)
);

CREATE TABLE risks (
    risk_id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    description TEXT NOT NULL,
    likelihood INTEGER NOT NULL CHECK (likelihood BETWEEN 1 AND 5),
    impact INTEGER NOT NULL CHECK (impact BETWEEN 1 AND 5),
    score INTEGER GENERATED ALWAYS AS (likelihood * impact) VIRTUAL,
    owner_role TEXT NOT NULL,
    response TEXT NOT NULL CHECK (response IN ('avoid', 'mitigate', 'transfer', 'accept')),
    mitigation TEXT NOT NULL,
    trigger TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'open' CHECK (state IN ('open', 'mitigated', 'closed', 'accepted')),
    review_due TEXT NOT NULL
);

CREATE TABLE risk_tasks (
    risk_id TEXT NOT NULL REFERENCES risks(risk_id) ON DELETE CASCADE,
    task_id TEXT NOT NULL REFERENCES tasks(task_id) ON DELETE CASCADE,
    PRIMARY KEY (risk_id, task_id)
);

CREATE TABLE metrics (
    metric_id TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    unit TEXT NOT NULL,
    direction TEXT NOT NULL CHECK (direction IN ('higher-is-better', 'lower-is-better', 'zero-is-required')),
    target_value REAL,
    current_value REAL,
    instrument TEXT NOT NULL,
    instrument_version TEXT NOT NULL,
    measured_at TEXT,
    evidence_id TEXT REFERENCES evidence(evidence_id),
    CHECK (current_value IS NULL OR measured_at IS NOT NULL)
);

CREATE TABLE releases (
    release_id TEXT PRIMARY KEY,
    version TEXT NOT NULL UNIQUE,
    source_commit TEXT NOT NULL CHECK (length(source_commit) = 40),
    artifact_digest TEXT NOT NULL,
    state TEXT NOT NULL DEFAULT 'candidate'
        CHECK (state IN ('candidate', 'accepted', 'rejected', 'published', 'withdrawn')),
    provenance_path TEXT,
    sbom_path TEXT,
    signature_path TEXT,
    created_at TEXT NOT NULL,
    accepted_at TEXT
);

CREATE TABLE release_requirements (
    release_id TEXT NOT NULL REFERENCES releases(release_id) ON DELETE CASCADE,
    requirement_id TEXT NOT NULL REFERENCES requirements(requirement_id) ON DELETE CASCADE,
    verdict TEXT NOT NULL CHECK (verdict IN ('PASS', 'FAIL', 'UNCONFIRMED', 'NOT_APPLICABLE')),
    evidence_id TEXT REFERENCES evidence(evidence_id),
    PRIMARY KEY (release_id, requirement_id),
    CHECK (verdict <> 'PASS' OR evidence_id IS NOT NULL)
);

CREATE TABLE evaluation_criteria (
    criterion_id TEXT PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    description TEXT NOT NULL,
    weight INTEGER NOT NULL CHECK (weight > 0),
    blocking INTEGER NOT NULL DEFAULT 0 CHECK (blocking IN (0, 1))
);

CREATE TABLE evaluations (
    evaluation_id TEXT PRIMARY KEY,
    question TEXT NOT NULL,
    release_id TEXT NOT NULL REFERENCES releases(release_id),
    reviewer_identity TEXT NOT NULL,
    reviewer_model TEXT,
    independence_tier TEXT NOT NULL CHECK (independence_tier IN ('instance', 'model', 'capability', 'human')),
    raw_report_path TEXT NOT NULL,
    raw_report_sha256 TEXT NOT NULL CHECK (length(raw_report_sha256) = 64),
    overall_verdict TEXT NOT NULL CHECK (overall_verdict IN (
        'adopt', 'pilot-selectively', 'do-not-adopt-yet', 'do-not-adopt', 'inconclusive'
    )),
    conducted_at TEXT NOT NULL,
    negative_control_evaluation_id TEXT
);

CREATE TABLE evaluation_scores (
    evaluation_id TEXT NOT NULL REFERENCES evaluations(evaluation_id) ON DELETE CASCADE,
    criterion_id TEXT NOT NULL REFERENCES evaluation_criteria(criterion_id),
    score REAL NOT NULL,
    rationale TEXT NOT NULL,
    evidence_id TEXT REFERENCES evidence(evidence_id),
    PRIMARY KEY (evaluation_id, criterion_id),
    CHECK (score >= 0)
);

CREATE TABLE waivers (
    waiver_id TEXT PRIMARY KEY,
    authoriser TEXT NOT NULL,
    reason TEXT NOT NULL,
    tracked_item_id TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    created_at TEXT NOT NULL
);

ALTER TABLE tasks ADD CONSTRAINT tasks_waiver_fk
    FOREIGN KEY (waiver_id) REFERENCES waivers(waiver_id);

CREATE TABLE run_log (
    run_id TEXT PRIMARY KEY,
    run_class TEXT NOT NULL,
    started_at TEXT NOT NULL,
    finished_at TEXT,
    source_commit TEXT NOT NULL CHECK (length(source_commit) = 40),
    command TEXT NOT NULL,
    outcome TEXT NOT NULL CHECK (outcome IN ('running', 'pass', 'fail', 'inconclusive', 'blind')),
    log_path TEXT NOT NULL,
    log_sha256 TEXT CHECK (log_sha256 IS NULL OR length(log_sha256) = 64)
);

CREATE VIEW requirement_coverage AS
SELECT r.requirement_id,
       r.title,
       COUNT(DISTINCT rt.task_id) AS task_count,
       COUNT(DISTINCT t.test_id) AS test_count,
       COUNT(DISTINCT e.evidence_id) FILTER (WHERE e.outcome = 'PASS') AS pass_evidence_count
FROM requirements r
LEFT JOIN requirement_tasks rt ON rt.requirement_id = r.requirement_id
LEFT JOIN test_cases t ON t.task_id = rt.task_id
LEFT JOIN evidence e ON e.task_id = rt.task_id
GROUP BY r.requirement_id, r.title;

CREATE VIEW unexecutable_requirements AS
SELECT requirement_id, title, task_count, test_count
FROM requirement_coverage
WHERE task_count = 0 OR test_count = 0;

CREATE VIEW open_blocking_findings AS
SELECT f.finding_id, f.title, f.severity, f.state
FROM findings f
WHERE f.state IN ('open', 'accepted-risk')
  AND f.severity IN ('critical', 'high');

CREATE VIEW phase_readiness AS
SELECT p.phase_id,
       p.name,
       COUNT(t.task_id) AS total_tasks,
       COUNT(t.task_id) FILTER (WHERE t.state = 'complete') AS complete_tasks,
       COUNT(t.task_id) FILTER (WHERE t.state = 'operator-blocked') AS blocked_tasks
FROM phases p
LEFT JOIN tasks t ON t.phase_id = p.phase_id
GROUP BY p.phase_id, p.name;

CREATE VIEW evaluation_weighted_scores AS
SELECT e.evaluation_id,
       ROUND(SUM(s.score * c.weight) / SUM(c.weight), 2) AS weighted_score,
       COUNT(*) FILTER (WHERE c.blocking = 1 AND s.score < 1.0) AS unmet_blocking_criteria
FROM evaluations e
JOIN evaluation_scores s ON s.evaluation_id = e.evaluation_id
JOIN evaluation_criteria c ON c.criterion_id = s.criterion_id
GROUP BY e.evaluation_id;

CREATE VIEW release_gate_summary AS
SELECT r.release_id,
       r.version,
       COUNT(rr.requirement_id) AS requirements_total,
       COUNT(rr.requirement_id) FILTER (WHERE rr.verdict = 'PASS') AS pass_count,
       COUNT(rr.requirement_id) FILTER (WHERE rr.verdict = 'FAIL') AS fail_count,
       COUNT(rr.requirement_id) FILTER (WHERE rr.verdict = 'UNCONFIRMED') AS unconfirmed_count
FROM releases r
LEFT JOIN release_requirements rr ON rr.release_id = r.release_id
GROUP BY r.release_id, r.version;

COMMIT;
