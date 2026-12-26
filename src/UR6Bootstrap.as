package {
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.display.StageAlign;
    import flash.display.StageScaleMode;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.net.URLRequest;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.text.TextField;
    import flash.text.TextFormat;

    // Deliberately unique: the original game defines its own class named Main.
    public final class UR6Bootstrap extends Sprite {
        private var gameLoader:Loader;

        public function UR6Bootstrap() {
            if (stage == null) {
                addEventListener("addedToStage", onAddedToStage);
            } else {
                startGame();
            }
        }

        private function onAddedToStage(event:Object):void {
            removeEventListener("addedToStage", onAddedToStage);
            startGame();
        }

        private function startGame():void {
            // Fit the complete game viewport to the device instead of keeping the
            // SWF at its fixed authoring size (which clipped the bottom UI).
            // SHOW_ALL preserves the game's aspect ratio and adapts on resize.
            stage.scaleMode = StageScaleMode.SHOW_ALL;
            stage.align = "";
            stage.frameRate = 60;

            gameLoader = new Loader();
            gameLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            gameLoader.contentLoaderInfo.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onSecurityError);

            // Keep the game's definitions in a child domain. The bootstrap class
            // has a unique name so it cannot shadow the game's own Main class.
            var gameDomain:ApplicationDomain = new ApplicationDomain(ApplicationDomain.currentDomain);
            var context:LoaderContext = new LoaderContext(false, gameDomain);
            gameLoader.load(new URLRequest("game.swf"), context);
            addChild(gameLoader);
        }

        private function onLoadError(event:IOErrorEvent):void {
            showError("Could not load game.swf\n" + event.text);
        }

        private function onSecurityError(event:SecurityErrorEvent):void {
            showError("SWF security error\n" + event.text);
        }

        private function showError(message:String):void {
            var label:TextField = new TextField();
            label.defaultTextFormat = new TextFormat("_sans", 18, 0xFFFFFF);
            label.width = stage.stageWidth > 0 ? stage.stageWidth : 800;
            label.height = 180;
            label.text = message;
            addChild(label);
        }
    }
}
