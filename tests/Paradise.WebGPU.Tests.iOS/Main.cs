using System.Runtime.InteropServices;
using Foundation;
using Paradise.WebGPU.Tests;
using UIKit;

UIApplication.Main(args, null, typeof(AppDelegate));

/// <summary>Runs the shared checks on launch, off the main thread, prints PASS or FAIL, and exits with the failure count.</summary>
[Register("AppDelegate")]
public class AppDelegate : UIApplicationDelegate
{
    // No window: the checks render offscreen, and the result goes to stdout
    public override bool FinishedLaunching(UIApplication application, NSDictionary? launchOptions)
    {
        // The layout checker is a static library linked into the app, like Dawn: its symbols are in the app's executable
        NativeLibrary.SetDllImportResolver(typeof(AppDelegate).Assembly,
            static (name, _, _) => name == "webgpu_layout_check" ? NativeLibrary.GetMainProgramHandle() : 0);

        _ = Task.Run(async () =>
        {
            var failures = 0;
            try
            {
                failures = await Checks.RunAsync(Console.WriteLine, DawnLayout.Check);
            }
            catch (Exception e)
            {
                Console.WriteLine(e);
                failures++;
            }

            Console.WriteLine(failures == 0 ? "PASS" : $"FAIL ({failures})");
            Environment.Exit(failures == 0 ? 0 : 1);
        });
        return true;
    }
}

/// <summary>The scene's delegate, which Info.plist names: an app built with the iOS 27 SDK must use UIKit's scene lifecycle.
/// It gives the scene no window, since the app shows nothing; the checks still start in <see cref="AppDelegate"/>.</summary>
[Register("SceneDelegate")]
public class SceneDelegate : UIResponder, IUIWindowSceneDelegate
{
}
