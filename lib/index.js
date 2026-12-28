'use strict';

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const name = 'comprehension-workflow';
const SKILLS = [
  'cw-discover',
  'cw-slices',
  'cw-design',
  'cw-build',
  'cw-walkthrough',
  'cw-prefs',
  'dumb-it-down',
];

function resolveSkillsRoot(config = {}) {
  const configuredSkillsDir = config?.skillsDir || config?.skillsPath;
  if (typeof configuredSkillsDir === 'string' && configuredSkillsDir.trim() !== '') {
    return path.resolve(configuredSkillsDir);
  }

  return path.join(os.homedir(), '.dsh', 'skills');
}

function logWarn(message) {
  console.warn(message);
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

function mountAllSkills(config = {}) {
  const skillsRoot = resolveSkillsRoot(config);
  const cleanups = SKILLS.map((skill) => {
    const sourceDir = path.resolve(__dirname, '..', 'skills', skill);
    const targetDir = path.join(skillsRoot, skill);
    return mountSkill(sourceDir, targetDir);
  });

  return () => {
    for (const cleanup of cleanups) {
      cleanup();
    }
  };
}

function apply(ctx, config = {}) {
  if (typeof ctx?.effect === 'function') {
    ctx.effect(() => mountAllSkills(config));
    return;
  }

  const cleanup = mountAllSkills(config);
  if (typeof ctx?.on === 'function') {
    ctx.on('dispose', cleanup);
  }
}

module.exports = {
  name,
  SKILLS,
  apply,
};
