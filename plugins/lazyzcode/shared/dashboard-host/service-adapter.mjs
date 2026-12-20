import { queryCheckpointHistory } from '../dashboard/ui/checkpoint-history.mjs';
import { executeCommand, readInput } from './commands.mjs';
import { collectPackageHealth } from '../dashboard/adapters/package-health.mjs';
import { runtimeTelemetry, attachCostHistory } from '../dashboard/adapters/telemetry.mjs';
import { readNativeWorkers } from '../dashboard/adapters/native-workers.mjs';
import { capabilities } from './capabilities.mjs';
import { safeRead, protectedServiceArtifact, ServiceError } from './service-files.mjs';
import { projectSnapshot } from './trusted-projection.mjs';
import { readZCodeCompletion } from './completion.mjs';
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';
import { executeProjectCommand, readProject, readProjectSource } from '../project/cli.mjs';
import { assessPlanTransition } from '../project/plans/lifecycle.mjs';
import { collectLocalGitFacts } from '../project/git-observation/local.mjs';
import { buildArtifactIndex } from '../project/artifacts/index.mjs';
import { renderRegisteredPreview } from '../project/artifacts/registered-preview.mjs';
import { renderArtifactPreview } from '../project/artifacts/preview.mjs';
import { architectureFixture } from '../dashboard/ui/architecture-model.mjs';
import { evidenceFixture } from '../dashboard/ui/evidence-model.mjs';
import { gitDetailModel, metricsDetailModel } from '../dashboard/ui/git-metrics-model.mjs';
const packageMetadata = createRequire(import.meta.url)('../../tooling/package.json');

export const zcodeAuthority = Object.freeze({
  readProjectHealth: async () => collectPackageHealth({ runtime: 'LazyZCode', packageVersion: packageMetadata.version, capabilities }),
  readProjectTelemetry: async (options, actor, snapshot) => {
    const project = snapshot ?? await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor });
    let run = null; let error = null;
    try { if (options.runId) run = zcodeAuthority.project(await readInput(options)); }
    catch (failure) { error = failure.code ?? 'RUN_READ_FAILED'; }
    const [telemetry, nativeWorkers] = await Promise.all([
      attachCostHistory(runtimeTelemetry(project, run, error), { runtime: 'LazyZCode',
        readFile: (reference, limit) => safeRead(options.projectRoot, reference, limit) }),
      readNativeWorkers(options.projectRoot, '.lazyzcode/native-subagent-events.jsonl', safeRead),
    ]);
    return { ...telemetry, native_workers: nativeWorkers };
  },
  read: readInput,
  execute: executeCommand,
  readHistory: async (options, request) => queryCheckpointHistory(await readInput(options), request,
    async revision => JSON.parse(await safeRead(options.projectRoot, `.lazyzcode/runs/${options.runId}/history/dashboard-${revision}/state.json`))),
  project: input => projectSnapshot(input, readZCodeCompletion(input, { packageVersion: packageMetadata.version })),
  readProject: (options, actor) => readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor }),
  readProjectSource: (options, actor, sourceId) => readProjectSource(
    { projectRoot: options.projectRoot, projectId: options.projectId, actor }, sourceId),
  commandProject: (options, actor, command) => executeProjectCommand(
    { projectRoot: options.projectRoot, projectId: options.projectId, actor }, command),
  assessProjectTransition: async (options, actor, request) => assessPlanTransition(
    await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor }),
    request.plan_id, request.to_lifecycle, request.payload ?? {}),
  readProjectArchitecture: async (options, actor) => architectureFixture({
    snapshot: await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor }),
  }),
  readProjectGit: async (options, actor) => {
    const project = await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor });
    const local = await collectLocalGitFacts({ repositoryRoot: options.projectRoot,
      sourceScope: project.sources.map(source => source.path) });
    const git = gitDetailModel({ local });
    return { git, metrics: metricsDetailModel({ scope: 'project', asOf: local.observed_at,
      projectionRevision: project.revision, git }) };
  },
  readProjectEvidence: async (options, actor) => {
    const project = await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor });
    return evidenceFixture({ index: await buildArtifactIndex(options.projectRoot, { snapshot: project }), snapshot: project });
  },
  readProjectEvidencePreview: async (options, actor, { artifact_id: artifactId, registered }) => {
    const project = await readProject({ projectRoot: options.projectRoot, projectId: options.projectId, actor });
    if (registered) return renderRegisteredPreview(options.projectRoot, project, {
      artifactId, safeRead, protectedPath: protectedServiceArtifact,
    });
    const index = await buildArtifactIndex(options.projectRoot, { snapshot: project });
    const entry = index.entries.find(candidate => candidate.id === artifactId);
    if (!entry) throw new ServiceError('UNKNOWN_ARTIFACT', 404);
    return renderArtifactPreview(options.projectRoot, entry, { readFile: async (_root, relative, limit) => {
      const bytes = await safeRead(options.projectRoot, relative, limit);
      if (entry.sha256 && createHash('sha256').update(bytes).digest('hex') !== entry.sha256) {
        throw new ServiceError('ARTIFACT_CHANGED', 409);
      }
      return { bytes };
    } });
  },
  readReference: (options, reference) => {
    if (protectedServiceArtifact(reference)) throw new ServiceError('PROTECTED_SERVICE_ARTIFACT', 403);
    return safeRead(options.projectRoot, reference);
  },
});
export const authorityFor = options => options.authority ?? zcodeAuthority;
