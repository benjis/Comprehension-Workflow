'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const name = 'comprehension-workflow';

const MIN_RUBY_MAJOR = 3;
const MIN_RUBY_MINOR = 3;

function resolveTargetDir(config = {}) {
  const configuredTarget = config?.skillTargetPath;
  if (typeof configuredTarget === 'string' && configuredTarget.trim() !== '') {
    return path.resolve(configuredTarget);
  }

  const configuredSkillsDir = config?.skillsDir || config?.skillsPath;
  if (typeof configuredSkillsDir === 'string' && configuredSkillsDir.trim() !== '') {
    return path.join(path.resolve(configuredSkillsDir), 'cw');
  }

  return path.join(os.homedir(), '.dsh', 'skills', 'cw');
}

function logWarn(message) {
  console.warn(message);
}

function checkRubyDependency() {
  try {
    const output = execFileSync('ruby', ['-v'], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    }).trim();

    const match = output.match(/ruby\s+(\d+)\.(\d+)\.(\d+)/i);
    if (!match) {
      logWarn(
        `[${name}] Unable to determine Ruby version from "${output}". Comprehension Workflow requires Ruby 3.3+.`
      );
      return;
    }

    const major = Number.parseInt(match[1], 10);
    const minor = Number.parseInt(match[2], 10);
    if (major < MIN_RUBY_MAJOR || (major === MIN_RUBY_MAJOR && minor < MIN_RUBY_MINOR)) {
      logWarn(
        `[${name}] Detected Ruby ${match[1]}.${match[2]}.${match[3]}, but Comprehension Workflow requires Ruby 3.3+.`
      );
    }
  } catch (error) {
    const detail = error?.message ? ` (${error.message})` : '';
    logWarn(
      `[${name}] Ruby 3.3+ is required for Comprehension Workflow, but 'ruby -v' failed${detail}.`
    );
  }
}

function pathExists(targetPath) {
  try {
    fs.lstatSync(targetPath);
    return true;
  } catch {
    return false;
  }
}

function mountSkill(sourceDir, targetDir) {
  if (!pathExists(sourceDir)) {
    logWarn(`[${name}] Skill source directory not found: ${sourceDir}`);
    return () => {};
  }

  if (pathExists(targetDir)) {
    return () => {};
  }

  fs.mkdirSync(path.dirname(targetDir), { recursive: true });

  let mode = 'symlink';
  try {
    const symlinkType = process.platform === 'win32' ? 'junction' : 'dir';
    fs.symlinkSync(sourceDir, targetDir, symlinkType);
  } catch {
    mode = 'copy';
    fs.cpSync(sourceDir, targetDir, { recursive: true });
  }

  return () => {
    try {
      if (!pathExists(targetDir)) {
        return;
      }
      const stat = fs.lstatSync(targetDir);
      if (mode === 'symlink' && stat.isSymbolicLink()) {
        fs.unlinkSync(targetDir);
      } else if (mode === 'copy' && stat.isDirectory()) {
        fs.rmSync(targetDir, { recursive: true, force: true });
      }
    } catch {
      // Ignore cleanup errors during disposal.
    }
  };
}

function apply(ctx, config = {}) {
  checkRubyDependency();

  const sourceDir = path.resolve(__dirname, '..', 'skills', 'cw');
  const targetDir = resolveTargetDir(config);

  if (typeof ctx?.effect === 'function') {
    ctx.effect(() => mountSkill(sourceDir, targetDir));
    return;
  }

  const cleanup = mountSkill(sourceDir, targetDir);
  if (typeof ctx?.on === 'function') {
    ctx.on('dispose', cleanup);
  }
}

module.exports = {
  name,
  apply,
};
