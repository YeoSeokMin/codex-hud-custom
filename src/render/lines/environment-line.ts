/**
 * Environment Line Renderer
 * Renders Codex-specific module status:
 * Format: 2 configs | mode: development | 3 extensions | N AGENTS.md | Approval: policy
 */

import type { HudData } from '../../types.js';
import { theme, colors, icons } from '../colors.js';
import { getMcpServerCount, getApprovalPolicyDisplay } from '../../collectors/codex-config.js';

/**
 * Render work mode with appropriate color
 */
function renderWorkMode(mode: 'development' | 'production' | 'unknown'): string {
  switch (mode) {
    case 'production':
      return theme.error('운영');
    case 'development':
      return theme.success('개발');
    default:
      return colors.dim('알수없음');
  }
}

/**
 * Render the environment line
 * Format: 2 configs | mode: dev | 3 extensions | N AGENTS.md | Approval: policy
 */
export function renderEnvironmentLine(data: HudData): string | null {
  const parts: string[] = [];
  
  // Codex-specific: Active configs count
  if (data.project.configsCount > 0) {
    parts.push(theme.info(`${data.project.configsCount}`) + colors.dim(' 설정'));
  }
  
  // Codex-specific: Work mode
  parts.push(colors.dim('모드: ') + renderWorkMode(data.project.workMode));
  
  // Codex-specific: Extensions count (MCP servers)
  if (data.project.extensionsCount > 0) {
    parts.push(theme.info(`${data.project.extensionsCount}`) + colors.dim(' 확장'));
  }
  
  // AGENTS.md count
  if (data.project.agentsMdCount > 0) {
    parts.push(theme.success(`${data.project.agentsMdCount}`) + colors.dim(' AGENTS.md'));
  }
  
  // INSTRUCTIONS.md count (if exists)
  if (data.project.instructionsMdCount > 0) {
    parts.push(theme.success(`${data.project.instructionsMdCount}`) + colors.dim(' INSTRUCTIONS.md'));
  }
  
  // Rules count (if exists)
  if (data.project.rulesCount > 0) {
    parts.push(theme.info(`${data.project.rulesCount}`) + colors.dim(' 규칙'));
  }
  
  // MCP servers count (legacy display, kept for backward compat)
  const mcpCount = getMcpServerCount(data.config);
  if (mcpCount > 0 && data.project.extensionsCount === 0) {
    // Only show if not already shown as extensions
    parts.push(theme.info(`${mcpCount}`) + colors.dim(' MCP'));
  }
  
  // Approval policy
  const approvalPolicy = getApprovalPolicyDisplay(data.config);
  parts.push(colors.dim('승인: ') + theme.value(approvalPolicy));
  
  // Sandbox mode (if set and not default)
  if (data.config.sandbox_mode) {
    const sandbox = data.config.sandbox_mode;
    let sandboxDisplay: string;
    if (sandbox === 'danger-full-access') {
      sandboxDisplay = theme.error('위험');
    } else if (sandbox === 'workspace-write') {
      sandboxDisplay = theme.warning('작업공간쓰기');
    } else {
      sandboxDisplay = theme.info(sandbox);
    }
    parts.push(colors.dim('샌드박스: ') + sandboxDisplay);
  }
  
  if (parts.length === 0) {
    return null;
  }
  
  return parts.join(` ${colors.dim(icons.pipe)} `);
}
