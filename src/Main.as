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

    public final class Main extends Sprite {
        private var gameLoader:Loader;

        public function Main() {
            stage.scaleMode = StageScaleMode.NO_SCALE;
            stage.align = StageAlign.TOP_LEFT;
            stage.frameRate = 60;
            gameLoader = new Loader();
            gameLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            gameLoader.contentLoaderInfo.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onSecurityError);
            var context:LoaderContext = new LoaderContext(false, ApplicationDomain.currentDomain);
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
