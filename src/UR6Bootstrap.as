package {
    import flash.display.Loader;
    import flash.display.Sprite;
    import flash.display.StageAlign;
    import flash.display.StageScaleMode;
    import flash.events.Event;
    import flash.events.IOErrorEvent;
    import flash.events.SecurityErrorEvent;
    import flash.events.TouchEvent;
    import flash.events.KeyboardEvent;
    import flash.net.URLRequest;
    import flash.system.ApplicationDomain;
    import flash.system.LoaderContext;
    import flash.ui.Keyboard;
    import flash.ui.Multitouch;
    import flash.ui.MultitouchInputMode;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.text.TextFormatAlign;
    import flash.utils.Dictionary;

    // Unique bootstrap class: the original game defines its own Main class.
    public final class UR6Bootstrap extends Sprite {
        private var gameLoader:Loader;
        private var controls:Sprite;
        private var activeTouches:Dictionary = new Dictionary();
        private var overlayBuilt:Boolean = false;

        public function UR6Bootstrap() {
            if (stage == null) addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
            else startGame();
        }

        private function onAddedToStage(event:Event):void {
            removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
            startGame();
        }

        private function startGame():void {
            // Stage3D has an independent backbuffer. SHOW_ALL scales the Flash
            // display list but can leave Starling's viewport/backbuffer mismatched.
            // NO_SCALE exposes actual device dimensions to the game's resize path.
            stage.scaleMode = StageScaleMode.NO_SCALE;
            stage.align = StageAlign.TOP_LEFT;
            stage.frameRate = 60;
            stage.addEventListener(Event.RESIZE, onStageResize);
            Multitouch.inputMode = MultitouchInputMode.TOUCH_POINT;

            gameLoader = new Loader();
            gameLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, onLoadError);
            gameLoader.contentLoaderInfo.addEventListener(SecurityErrorEvent.SECURITY_ERROR, onSecurityError);
            var gameDomain:ApplicationDomain = new ApplicationDomain(ApplicationDomain.currentDomain);
            var context:LoaderContext = new LoaderContext(false, gameDomain);
            gameLoader.load(new URLRequest("game.swf"), context);
            addChild(gameLoader);
            buildControls();
        }

        private function onStageResize(event:Event):void { layoutControls(); }

        private function buildControls():void {
            if (overlayBuilt) return;
            overlayBuilt = true;
            controls = new Sprite();
            controls.mouseChildren = true;
            addChild(controls);

            // Left: lean and nitro. Right: throttle, reverse and stunt.
            addButton("LEAN −", Keyboard.LEFT, "leanBack");
            addButton("LEAN +", Keyboard.RIGHT, "leanForward");
            addButton("NITRO X", 88, "nitro");
            addButton("GO", Keyboard.UP, "accelerate");
            addButton("REV", Keyboard.DOWN, "reverse");
            addButton("JUMP", Keyboard.SPACE, "jump");
            addButton("MAP M", 77, "map");
            addButton("PAUSE", Keyboard.ESCAPE, "pause");
            layoutControls();
            stage.addEventListener(TouchEvent.TOUCH_END, onTouchEnd, false, 1000);
            stage.addEventListener(TouchEvent.TOUCH_OUT, onTouchEnd, false, 1000);
        }

        private function addButton(label:String, keyCode:uint, id:String):void {
            var button:Sprite = new Sprite();
            button.name = id;
            button.buttonMode = true;
            button.mouseEnabled = true;
            button.touchEnabled = true;
            button.graphics.beginFill(0x101820, 0.58);
            button.graphics.lineStyle(2, 0xFFFFFF, 0.72);
            button.graphics.drawRoundRect(0, 0, 64, 56, 16, 16);
            button.graphics.endFill();
            var tf:TextField = new TextField();
            tf.defaultTextFormat = new TextFormat("_sans", 11, 0xFFFFFF, true, null, null, null, null, TextFormatAlign.CENTER);
            tf.width = 62; tf.height = 24; tf.x = 1; tf.y = 17;
            tf.selectable = false; tf.mouseEnabled = false; tf.text = label;
            button.addChild(tf);
            button.addEventListener(TouchEvent.TOUCH_BEGIN, function(e:TouchEvent):void {
                e.stopImmediatePropagation();
                if (activeTouches[e.touchPointID] == null) {
                    activeTouches[e.touchPointID] = keyCode;
                    sendKey(keyCode, true);
                }
            });
            controls.addChild(button);
        }

        private function layoutControls():void {
            if (!controls) return;
            var w:Number = stage.stageWidth;
            var h:Number = stage.stageHeight;
            place("leanBack", 18, h - 132);
            place("leanForward", 90, h - 132);
            place("nitro", 54, h - 66);
            place("accelerate", w - 162, h - 132);
            place("reverse", w - 90, h - 132);
            place("jump", w - 90, h - 66);
            place("map", 18, 18);
            place("pause", w - 82, 18);
        }

        private function place(id:String, x:Number, y:Number):void {
            for (var i:int = 0; i < controls.numChildren; i++) {
                var b:Sprite = controls.getChildAt(i) as Sprite;
                if (b && b.name == id) { b.x = x; b.y = y; return; }
            }
        }

        private function onTouchEnd(event:TouchEvent):void {
            var key:Object = activeTouches[event.touchPointID];
            if (key != null) {
                sendKey(uint(key), false);
                delete activeTouches[event.touchPointID];
            }
        }

        private function sendKey(code:uint, down:Boolean):void {
            if (!stage) return;
            stage.dispatchEvent(new KeyboardEvent(down ? KeyboardEvent.KEY_DOWN : KeyboardEvent.KEY_UP,
                true, false, 0, code));
        }

        private function onLoadError(event:IOErrorEvent):void { showError("Could not load game.swf\n" + event.text); }
        private function onSecurityError(event:SecurityErrorEvent):void { showError("SWF security error\n" + event.text); }

        private function showError(message:String):void {
            var label:TextField = new TextField();
            label.defaultTextFormat = new TextFormat("_sans", 18, 0xFFFFFF);
            label.width = stage.stageWidth > 0 ? stage.stageWidth : 800;
            label.height = 180; label.text = message; addChild(label);
        }
    }
}