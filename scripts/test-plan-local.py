"""Run the pure Kotlin state-machine tests using cached compiler jars (no Gradle daemon)."""
from pathlib import Path
import subprocess, os
root = Path(__file__).resolve().parents[1]
cache = Path.home() / '.gradle/caches/modules-2/files-2.1'
def jar(group, artifact, version):
    return next(p for p in (cache/group/artifact/version).rglob('*.jar') if not p.name.endswith(('-sources.jar', '-javadoc.jar')))
compiler = [jar('org.jetbrains.kotlin', a, '2.1.20') for a in ['kotlin-compiler-embeddable', 'kotlin-stdlib', 'kotlin-script-runtime', 'kotlin-daemon-embeddable']]
compiler += [jar('org.jetbrains.intellij.deps', 'trove4j', '1.0.20200330'), jar('org.jetbrains.kotlinx','kotlinx-coroutines-core-jvm','1.8.0'), jar('org.jetbrains','annotations','13.0')]
junit = [jar('junit','junit','4.13.2'), jar('org.hamcrest','hamcrest-core','1.3')]
stdlib = jar('org.jetbrains.kotlin','kotlin-stdlib','2.1.20')
out = root/'android/app/build/local-plan-tests'; out.mkdir(parents=True, exist_ok=True)
java_home = subprocess.check_output(['/usr/libexec/java_home','-v','17'], text=True).strip()
java = str(Path(java_home)/'bin/java')
cp = os.pathsep.join(map(str,[stdlib,*junit]))
subprocess.run([java,'-cp',os.pathsep.join(map(str,compiler)),'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler','-no-stdlib','-no-reflect','-jvm-target','17','-classpath',cp,'-d',str(out),str(root/'android/app/src/main/java/personal/notenaru/InsertPlan.kt'),str(root/'android/app/src/test/java/personal/notenaru/InsertPlanTest.kt')], check=True)
subprocess.run([java,'-cp',os.pathsep.join([str(out),cp]),'org.junit.runner.JUnitCore','personal.notenaru.InsertPlanTest'],check=True)

# Optional source compilation against the same locally cached Android/Compose artifacts.
# This checks source references but does not package, install, or run an APK.
import sys
if '--compile-app' in sys.argv:
    classes = list((Path.home()/'.gradle/caches/8.11.1/transforms').glob('*/transformed/*/jars/classes.jar'))
    classes += list((Path.home()/'.gradle/caches/8.11.1/transforms').glob('*/transformed/*/jars/libs/*.jar'))
    classes += [jar('androidx.lifecycle','lifecycle-common-jvm','2.8.7'), jar('org.jetbrains.kotlinx','kotlinx-coroutines-core-jvm','1.8.0')]
    classes += [Path.home()/'Library/Android/sdk/platforms/android-36/android.jar', stdlib]
    plugin = jar('org.jetbrains.kotlin','kotlin-compose-compiler-plugin-embeddable','2.1.20')
    out = root/'android/app/build/local-source-check'; out.mkdir(exist_ok=True)
    sources = list((root/'android/app/src/main/java').rglob('*.kt'))
    subprocess.run([java,'-cp',os.pathsep.join(map(str,compiler)),'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler','-no-stdlib','-no-reflect','-jvm-target','17',f'-Xplugin={plugin}','-classpath',os.pathsep.join(map(str,classes)),'-d',str(out),*map(str,sources)],check=True)
    print('Android Kotlin/Compose source compilation passed; APK packaging not performed')
