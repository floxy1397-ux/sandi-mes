/* Sandi 2.4 — реестр 3D-рецептов подарков. id подарка = id модели. */
import common from "./gifts-recipes-common.js";
import epic from "./gifts-recipes-epic.js";

export const RECIPES = Object.assign({}, common, epic);
export function getRecipe(id) { return RECIPES[id] || null; }
export function hasModel(id) { return !!RECIPES[id]; }
export const RECIPE_IDS = Object.keys(RECIPES);
