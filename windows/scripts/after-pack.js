// electron-builder afterPack hook: sets StickyBar.exe's icon and version info.
// Uses resedit (pure JS), so Windows builds work from macOS without Wine/rcedit.
const fs = require('fs');
const path = require('path');

exports.default = async function afterPack(context) {
  if (context.electronPlatformName !== 'win32') return;
  const ResEdit = await import('resedit');
  const { appInfo } = context.packager;
  const exePath = path.join(context.appOutDir, `${appInfo.productFilename}.exe`);

  const exe = ResEdit.NtExecutable.from(fs.readFileSync(exePath), { ignoreCert: true });
  const res = ResEdit.NtExecutableResource.from(exe);

  const iconFile = ResEdit.Data.IconFile.from(fs.readFileSync(path.join(__dirname, '..', 'assets', 'icon.ico')));
  const group = ResEdit.Resource.IconGroupEntry.fromEntries(res.entries)[0];
  ResEdit.Resource.IconGroupEntry.replaceIconsForResource(
    res.entries, group ? group.id : 1, group ? group.lang : 1033, iconFile.icons.map((i) => i.data),
  );

  const [major, minor, patch] = appInfo.version.split('.').map(Number);
  const info = ResEdit.Resource.VersionInfo.fromEntries(res.entries)[0] || ResEdit.Resource.VersionInfo.createEmpty();
  const lang = { lang: 1033, codepage: 1200 };
  info.setFileVersion(major, minor, patch, 0, 1033);
  info.setProductVersion(major, minor, patch, 0, 1033);
  info.setStringValues(lang, {
    ProductName: 'StickyBar',
    FileDescription: 'StickyBar',
    CompanyName: 'Gopinath',
    InternalName: 'StickyBar',
    OriginalFilename: 'StickyBar.exe',
    FileVersion: appInfo.version,
    ProductVersion: appInfo.version,
    LegalCopyright: `© ${new Date().getFullYear()} Gopinath`,
  });
  info.outputToResourceEntries(res.entries);

  res.outputResource(exe);
  fs.writeFileSync(exePath, Buffer.from(exe.generate()));
  console.log('  • set StickyBar.exe icon and version info');
};
